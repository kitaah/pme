#!/bin/sh
# Test de montee en charge et de disponibilite, sur le cluster ou tourne l'application (la VM de demonstration).
# Lance par `make charge` (Minikube de l'ordinateur, tunnel ouvert) ou `make vm-charge` (cluster de la VM, depuis l'ordinateur).
# Hors pipeline, comme le permet la consigne : en entreprise, ce test vise la recette avant un pic de frequentation.
#
# Ce qu'il prouve, en 2 min 30 environ (format adapte a une demonstration orale) :
#   1. sous la charge, l'autoscaler (HPA) ajoute des pods a l'API (plus que son minimum) ;
#   2. un pod de l'API supprime en pleine charge est recree, sans faire depasser 1 % d'erreurs ;
#   3. les seuils de k6 tiennent : moins de 1 % d'erreurs, p95 sous 1 s malgre la saturation du debut
#      (tests/performance/load.js, profil montee).
#
# Prerequis : kubectl et k6 (installes par Ansible dans la VM, a installer sur l'ordinateur pour make charge),
# metrics-server et l'application deployee. Rien a saisir : le jeton est obtenu automatiquement.
#
# Jeton : l'API et Traefik n'acceptent que les jetons du client `pme-web` (l'interface), qui n'autorise que la connexion
# par le navigateur. Pour la duree du test, le script cree dans Keycloak un membre de test (mot de passe aleatoire,
# jamais affiche) et autorise la connexion directe sur `pme-web`, obtient un vrai jeton de membre, puis supprime le
# compte et retire l'autorisation a la fin, meme en cas d'echec. Il passe par la ligne de commande d'administration de
# Keycloak (kcadm.sh), executee dans le pod de Keycloak, avec le compte administrateur du Secret pme-secrets.
# Un jeton deja obtenu peut etre fourni dans ACCESS_TOKEN : le compte de test n'est alors pas cree.
#
# Lance a la main (make charge, make vm-charge) ou par le job manuel test:performance:scale de la pipeline, qui se
# connecte a la VM et y lance make charge. Dans les deux cas :
#   - un seul test a la fois par cluster (verrou flock) : deux tests simultanes se generaient (limites de debit, pod
#     supprime, compte de test) ;
#   - les resultats du test precedent sont effaces au demarrage : un test interrompu ne laisse jamais croire a un
#     resultat qui n'est pas le sien ;
#   - la version testee (commit du depot) est affichee et ecrite dans version.txt. EXPECTED_COMMIT, fourni par la
#     pipeline, declenche un avertissement si la version testee n'est pas celle du commit de la pipeline.
#
# Les limites de debit (Traefik et API : 200 requetes par minute et par adresse) bloqueraient une charge envoyee depuis
# une seule machine. Elles sont levees pendant le test, comme dans le job test:performance de la pipeline, puis retablies a la fin,
# meme en cas d'echec. Le retour a la limite normale redemarre les pods de l'API, sans attendre.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
NS="${NS:-pme}"
APP_URL="${APP_URL:-https://pme.localhost}"
VUS="${VUS:-40}"
KILL_AFTER="${KILL_AFTER:-120}" # delai maximal (s) avant la perte d'un pod : on la declenche des que l'autoscaler a ajoute un pod
OUT="${OUT:-$ROOT/scaling-results}"
mkdir -p "$OUT"

# Un seul test a la fois sur ce cluster. Le verrou est libere automatiquement a la fin du script, meme s'il est tue.
if command -v flock >/dev/null; then
  exec 9>"${TMPDIR:-/tmp}/pme-charge-$NS.lock"
  flock -n 9 || { echo "Un test de montee en charge est deja en cours sur ce cluster : attendre sa fin, puis relancer." >&2; exit 1; }
fi
# Resultats du test precedent effaces : le dossier ne contient que ceux de ce test.
rm -f "$OUT/summary.json" "$OUT/hpa.log" "$OUT/k6.log" "$OUT/version.txt"

# Version testee : commit du depot qui lance le test (celui de la VM pour make vm-charge et le job de la pipeline).
version=$(git -C "$ROOT" log -1 --format='%h %s' 2>/dev/null || echo "inconnue (pas de depot Git)")
echo "Version testee : $version" | tee "$OUT/version.txt"
if [ -n "${EXPECTED_COMMIT:-}" ]; then
  tested=$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo "")
  if [ "$tested" != "$EXPECTED_COMMIT" ]; then
    echo "  ATTENTION : la version testee n'est pas celle du commit de la pipeline ($EXPECTED_COMMIT)." | tee -a "$OUT/version.txt"
    echo "  Si le code, le Makefile ou ce script ont change : git push, puis make vm-deploy, puis relancer." | tee -a "$OUT/version.txt"
  fi
fi

KEYCLOAK_URL="${KEYCLOAK_URL:-https://keycloak.localhost}"
TEST_USER="charge-k6"
ACCESS_TOKEN="${ACCESS_TOKEN:-}"
for tool in kubectl k6 curl python3; do
  command -v "$tool" >/dev/null || { echo "$tool est introuvable" >&2; exit 1; }
done

echo "== 1. Verifications"
kubectl -n "$NS" get hpa pme-api >/dev/null
kubectl get --raw /apis/metrics.k8s.io/v1beta1 >/dev/null 2>&1 || { echo "metrics-server ne repond pas (make metrics-server)" >&2; exit 1; }
kubectl -n cert-manager get secret pme-ca -o jsonpath='{.data.ca\.crt}' | base64 -d >"$OUT/ca.crt"
export SSL_CERT_FILE="$OUT/ca.crt" # k6 fait confiance a l'autorite locale : TLS verifie, pas d'option d'insecurite
# Les sondes de sante (/api/health) ne sont pas exposees par l'ingress : on verifie la page d'accueil, puis la route de
# l'API, qui doit refuser une requete sans jeton (401 emis par Traefik).
code=$(curl -s -o /dev/null -w '%{http_code}' --cacert "$OUT/ca.crt" "$APP_URL/")
[ "$code" = 200 ] && code=$(curl -s -o /dev/null -w '%{http_code}' --cacert "$OUT/ca.crt" "$APP_URL/api/v1/listings/mine")
[ "$code" = 401 ] || { echo "Application injoignable sur $APP_URL (HTTP $code) : application deployee ? tunnel ouvert (make tunnel) ?" >&2; exit 1; }
min=$(kubectl -n "$NS" get hpa pme-api -o jsonpath='{.spec.minReplicas}')
start=$(kubectl -n "$NS" get hpa pme-api -o jsonpath='{.status.currentReplicas}')
if [ "$start" -gt "$min" ]; then
  # Apres une charge ou un redemarrage (pic de processeur au demarrage de Node), l'autoscaler garde ses pods 5 minutes
  # avant d'en retirer (fenetre de stabilisation). On la ramene a 0 le temps de revenir au minimum, puis on la retablit :
  # sans depart au minimum, l'ajout de pods ne pourrait pas etre demontre.
  window=$(kubectl -n "$NS" get hpa pme-api -o jsonpath='{.spec.behavior.scaleDown.stabilizationWindowSeconds}')
  window=${window:-300}
  echo "  L'API a $start pods (charge ou redemarrage recent) : retour a $min pods (jusqu'a 2 minutes)"
  kubectl -n "$NS" patch hpa pme-api --type merge -p '{"spec":{"behavior":{"scaleDown":{"stabilizationWindowSeconds":0}}}}' >/dev/null
  for _ in $(seq 1 24); do
    start=$(kubectl -n "$NS" get hpa pme-api -o jsonpath='{.status.currentReplicas}')
    [ "$start" -le "$min" ] && break
    sleep 5
  done
  kubectl -n "$NS" patch hpa pme-api --type merge -p "{\"spec\":{\"behavior\":{\"scaleDown\":{\"stabilizationWindowSeconds\":$window}}}}" >/dev/null
  if [ "$start" -gt "$min" ]; then
    echo "L'API a toujours $start pods : sa charge reste elevee. Verifier avec make hpa, puis relancer." >&2
    exit 1
  fi
fi
echo "  OK  application joignable, l'API tourne sur $start pods (minimum de l'autoscaler)"

old_rate=$(kubectl -n "$NS" get middleware rate-limit -o jsonpath='{.spec.rateLimit.average}')
old_throttle=$(kubectl -n "$NS" get deploy pme-api -o jsonpath='{.spec.template.spec.containers[?(@.name=="api")].env[?(@.name=="THROTTLE_LIMIT")].value}')
MONITOR=""
K6=""
KC_ACCOUNT=""

# Commandes d'administration de Keycloak, dans son pod. Les identifiants passent par l'entree standard, jamais par
# une ligne de commande. Entree : identifiant et mot de passe de l'administrateur, puis une valeur facultative (EXTRA).
kcadm() {
  kubectl -n "$NS" exec -i deploy/keycloak -c keycloak -- /bin/bash -eu -c '
    K=/opt/keycloak/bin/kcadm.sh; C=/tmp/kcadm-charge.config
    read -r ADMIN_USER; read -r ADMIN_PASSWORD; read -r EXTRA || EXTRA=""
    exec </dev/null # tout est lu : kcadm.sh (Java) ne doit rien trouver sur son entree
    "$K" config credentials --config "$C" --server http://localhost:8080 --realm master \
      --user "$ADMIN_USER" --password "$ADMIN_PASSWORD" >/dev/null 2>&1
    web=$("$K" get clients --config "$C" -r pme -q clientId=pme-web --fields id --format csv --noquotes)
    user_id() { "$K" get users --config "$C" -r pme -q username='"$TEST_USER"' -q exact=true --fields id --format csv --noquotes; }
    '"$1"'
    rm -f "$C"'
}
admin_credentials() {
  kubectl -n "$NS" get secret pme-secrets -o jsonpath='{.data.keycloak-admin-username}' | base64 -d; echo
  kubectl -n "$NS" get secret pme-secrets -o jsonpath='{.data.keycloak-admin-password}' | base64 -d; echo
}
remove_test_account() {
  admin_credentials | kcadm '
    "$K" update "clients/$web" --config "$C" -r pme -s directAccessGrantsEnabled=false
    id=$(user_id); [ -z "$id" ] || "$K" delete "users/$id" --config "$C" -r pme' >/dev/null 2>&1
}

restore() {
  status=$?
  [ -n "$K6" ] && kill "$K6" 2>/dev/null || true
  [ -n "$MONITOR" ] && kill "$MONITOR" 2>/dev/null || true
  if [ -n "$KC_ACCOUNT" ]; then
    echo "== Suppression du membre de test et retrait de la connexion directe sur pme-web"
    remove_test_account || echo "  ATTENTION : nettoyage de Keycloak incomplet, relancer le test le refera" >&2
  fi
  echo "== Retour aux limites de debit normales ($old_rate et $old_throttle par minute)"
  kubectl -n "$NS" patch middleware rate-limit --type merge -p "{\"spec\":{\"rateLimit\":{\"average\":$old_rate}}}" >/dev/null || true
  kubectl -n "$NS" set env deploy/pme-api "THROTTLE_LIMIT=$old_throttle" >/dev/null || true
  exit "$status"
}
trap restore EXIT INT TERM

echo "== 2. Limites de debit levees pour la duree du test"
kubectl -n "$NS" patch middleware rate-limit --type merge -p '{"spec":{"rateLimit":{"average":1000000}}}' >/dev/null
kubectl -n "$NS" set env deploy/pme-api THROTTLE_LIMIT=1000000 >/dev/null
kubectl -n "$NS" rollout status deploy/pme-api --timeout=120s
# Les pods redemarres n'ont pas encore de mesure : sans elle, l'autoscaler ne peut pas reagir (plus d'une minute perdue
# pendant la charge). On attend donc que metrics-server ait mesure CHAQUE pod actuel de l'API. Le champ de l'autoscaler
# ne suffit pas : il garde l'ancienne valeur (celle des pods d'avant le redemarrage) jusqu'a son prochain calcul.
echo "  Attente des premieres mesures de charge des nouveaux pods (jusqu'a 3 minutes)"
ready=""
for _ in $(seq 1 90); do
  pods=$(kubectl -n "$NS" get pods -l app=pme-api --field-selector=status.phase=Running --no-headers 2>/dev/null | wc -l)
  measured=$(kubectl -n "$NS" top pods -l app=pme-api --no-headers 2>/dev/null | wc -l)
  [ "$pods" -ge "$min" ] && [ "$measured" -ge "$pods" ] && { ready=oui; break; }
  sleep 2
done
[ -n "$ready" ] && echo "  OK  chaque pod de l'API est mesure par metrics-server" || echo "  ATTENTION : mesures incompletes, l'autoscaler reagira plus tard"
sleep 20 # l'autoscaler recalcule toutes les 15 s : on lui laisse le temps de lire ces mesures

if [ -z "$ACCESS_TOKEN" ]; then
  echo "== 3. Jeton d'un membre de test, obtenu aupres de Keycloak"
  # Mot de passe aleatoire, conforme a la politique du realm (12 caracteres, majuscule, minuscule, chiffre).
  password="Aa1$(head -c 48 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)"
  KC_ACCOUNT=oui
  remove_test_account || true # reste d'un test interrompu
  { admin_credentials; printf '%s\n' "$password"; } | kcadm '
    "$K" update "clients/$web" --config "$C" -r pme -s directAccessGrantsEnabled=true
    "$K" create users --config "$C" -r pme -s username='"$TEST_USER"' -s enabled=true -s emailVerified=true \
      -s email='"$TEST_USER"'@pme.invalid -s firstName=Test -s lastName=Charge >/dev/null 2>&1
    "$K" set-password --config "$C" -r pme --username '"$TEST_USER"' --new-password "$EXTRA"
    "$K" add-roles --config "$C" -r pme --uusername '"$TEST_USER"' --rolename membre' >/dev/null ||
    { echo "Creation du membre de test impossible dans Keycloak" >&2; exit 1; }
  form="$OUT/.login"
  ( umask 077; printf 'grant_type=password&client_id=pme-web&scope=openid&username=%s&password=%s' "$TEST_USER" "$password" >"$form" )
  ACCESS_TOKEN=$(curl -s --cacert "$OUT/ca.crt" --data "@$form" "$KEYCLOAK_URL/realms/pme/protocol/openid-connect/token" |
    python3 -c 'import json, sys; print(json.load(sys.stdin).get("access_token", ""))')
  rm -f "$form"
  [ -n "$ACCESS_TOKEN" ] || { echo "Keycloak n'a pas delivre de jeton au membre de test" >&2; exit 1; }
fi
code=$(curl -s -o /dev/null -w '%{http_code}' --cacert "$OUT/ca.crt" -H "Authorization: Bearer $ACCESS_TOKEN" "$APP_URL/api/v1/listings/mine?limit=1")
[ "$code" = 200 ] || { echo "Le jeton est refuse par l'API (HTTP $code)" >&2; exit 1; }
echo "  OK  jeton de membre accepte par l'API (valable 5 minutes, le test en dure moins de 2)"

echo "== 4. Charge : $VUS utilisateurs pendant 1 a 3 minutes, perte d'un pod une fois l'autoscaler intervenu"
: >"$OUT/hpa.log"
(
  start=$(date +%s)
  while :; do
    line=$(kubectl -n "$NS" get hpa pme-api -o jsonpath='{.status.currentReplicas} {.status.currentMetrics[0].resource.current.averageUtilization}' 2>/dev/null || true)
    cpu=${line#* }
    echo "$(( $(date +%s) - start ))s pods=${line% *} cpu=${cpu:-?}%" >>"$OUT/hpa.log"
    sleep 5
  done
) &
MONITOR=$!
start0=$(date +%s)
ACCESS_TOKEN="$ACCESS_TOKEN" k6 run --quiet -e APP_URL="$APP_URL" -e PROFILE=montee -e VUS="$VUS" -e DURATION=3m \
  --summary-export="$OUT/summary.json" "$ROOT/tests/performance/load.js" >"$OUT/k6.log" 2>&1 &
K6=$!
# La perte d'un pod n'a de sens qu'une fois l'autoscaler intervenu : on attend l'ajout d'un pod (au plus $KILL_AFTER s,
# metrics-server peut etre lent sur un ordinateur charge), puis on laisse 10 s au nouveau pod pour servir.
waited=0
while [ "$waited" -lt "$KILL_AFTER" ]; do
  now=$(kubectl -n "$NS" get hpa pme-api -o jsonpath='{.status.currentReplicas}' 2>/dev/null || true)
  [ "${now:-0}" -gt "$min" ] && { sleep 10; break; }
  sleep 3; waited=$((waited + 3))
done
pod=$(kubectl -n "$NS" get pods -l app=pme-api -o name | head -n 1)
echo "  Suppression de $pod en pleine charge"
kubectl -n "$NS" delete "$pod" --wait=false >/dev/null
echo "$(( $(date +%s) - start0 ))s : $pod supprime" >>"$OUT/hpa.log"
# k6 est configure pour 3 minutes, mais on l'arrete 30 s apres la perte du pod : le temps de verifier que le service
# continue, sans rallonger le test. L'arret propre (SIGINT) produit quand meme le bilan et evalue les seuils.
sleep 30
kill -INT "$K6" 2>/dev/null || true
k6_status=0
wait "$K6" || k6_status=$?
[ "$k6_status" -eq 105 ] && k6_status=0 # 105 : arret demande volontairement
K6=""
kill "$MONITOR" 2>/dev/null || true
MONITOR=""

echo "== 5. Bilan"
cat "$OUT/hpa.log"
max=$(sed -n 's/.*pods=\([0-9]*\).*/\1/p' "$OUT/hpa.log" | sort -n | tail -n 1)
kubectl -n "$NS" rollout status deploy/pme-api --timeout=60s >/dev/null && back=oui || back=non
python3 - "$OUT/summary.json" <<'PY' || true
import json, sys
m = json.load(open(sys.argv[1]))["metrics"]
print(f"  p95 du depot : {m['http_req_duration{name:create_listing}']['p(95)']:.0f} ms")
print(f"  p95 de la consultation : {m['http_req_duration{name:my_listings}']['p(95)']:.0f} ms")
print(f"  taux d'erreurs : {100 * m['http_req_failed']['value']:.2f} %")
print(f"  requetes : {m['http_reqs']['count']}")
PY
echo "  pods de l'API : $start au depart, ${max:-?} au plus fort de la charge ; pod supprime recree : $back"
ko=0
if [ "$k6_status" -ne 0 ]; then
  echo "  KO  k6 a echoue (code $k6_status, 99 = seuil depasse). Fin de $OUT/k6.log :"
  tail -n 30 "$OUT/k6.log" | sed 's/^/      /'
  ko=1
fi
if [ "${max:-0}" -le "$min" ]; then
  echo "  KO  l'autoscaler n'a pas ajoute de pod. Etat de l'autoscaler :"
  kubectl -n "$NS" describe hpa pme-api | sed -n '/Conditions:/,/Events:/p' | sed 's/^/      /'
  ko=1
fi
[ "$back" = oui ] || { echo "  KO  le pod supprime n'a pas ete recree a temps"; ko=1; }
[ "$ko" -eq 0 ] && echo "  OK  montee en charge et disponibilite demontrees"
exit "$ko"
