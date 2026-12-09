# Tests de performance

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Vérifie que l'API reste rapide et fiable quand plusieurs utilisateurs s'en servent en même temps |
| **Job** | `test:performance` ; le test de montée en charge se lance à la demande : `make charge`, `make vm-charge` ou le job manuel `test:performance:scale` |
| **Outil** | k6 1.4.0 |
| **Déclencheur** | Chaque pipeline, sur la branche principale |
| **Seuil principal** | 95 % des dépôts d'annonce répondent en moins de 500 ms |

## Description

Les tests de performance vérifient que l'API reste rapide et fiable quand plusieurs utilisateurs s'en servent en même temps. Le test échoue si un seuil de temps de réponse ou d'erreurs est dépassé : il peut donc bloquer une pipeline.

**Le problème qu'ils résolvent.**
Un test fonctionnel vérifie qu'une réponse est correcte, pas qu'elle arrive vite quand plusieurs personnes demandent en même temps. Sans test de charge, une lenteur n'apparaît qu'en situation réelle.

**Comment ils fonctionnent.**
k6 simule des utilisateurs virtuels qui déposent des annonces et lisent leur liste, puis compare les temps de réponse et le taux d'erreurs à des seuils. Si un seuil est dépassé, le job échoue.

**Définitions**

| Terme | Définition |
|---|---|
| **Faux fournisseur d'identité** | petit serveur local qui signe un jeton de test à la place de Keycloak. |
| **Percentile 95** | durée en dessous de laquelle se situent 95 % des réponses. |
| **Seuil** | limite à ne pas dépasser. Si elle est dépassée, k6 signale un échec. |
| **Test de charge** | test qui envoie beaucoup de demandes à une application pour vérifier qu'elle reste rapide. |
| **Utilisateur virtuel** | utilisateur simulé par k6, qui répète un scénario en boucle. |

## Ce qui est vérifié

Chaque utilisateur virtuel dépose une annonce, attend une seconde, lit la liste de ses annonces, puis attend encore une
seconde. Le scénario recommence tant que le test dure.

Le dépôt est envoyé en JSON, sans photo : le test mesure le parcours texte (validation, base, événement), pas le traitement de
l'image ni l'envoi vers [Garage](../outils/garage.md), qui seront plus coûteux.

**Contrôles du scénario**

| Contrôle | Attendu |
|---|---|
| **Dépôt d'une annonce** | Réponse 201, avec le statut « en attente de validation ». |
| **Lecture de mes annonces** | Réponse 200. |

**Seuils**

| Mesure | Seuil |
|---|---|
| **Erreurs HTTP** | Moins de 1 %. |
| **Dépôt d'annonce, percentile 95** | Moins de 500 ms. |
| **Lecture de mes annonces, percentile 95** | Moins de 500 ms. |
| **Contrôles réussis** | Plus de 99 %. |

**Profils de charge**

| Profil | Utilisateurs | Durée | Où |
|---|---|---|---|
| **ci** | 10 | 1 minute | Dans la pipeline, sur l'API démarrée dans le job. |
| **complet** | 20 | 1 minute 45 | Profil par défaut de k6, non utilisé par la pipeline. |
| **montee** | 40 (réglable par `VUS`) | 1 à 3 minutes (arrêt 30 s après la perte d'un pod) | Test de montée en charge sur le cluster : `make charge` (Minikube de l'ordinateur) ou `make vm-charge` (VM). |

Les trois profils utilisent le même scénario et les mêmes seuils, sauf le p95 du profil « montee », fixé à 1 seconde :
la charge y dépasse volontairement la capacité des pods de départ jusqu'à ce que l'autoscaler en ajoute, et la latence de
cette phase de saturation est attendue. La disponibilité y est jugée par les erreurs, qui doivent rester sous 1 %, perte
d'un pod comprise. Le profil « montee » raccourcit la pause entre deux
requêtes (0,2 seconde au lieu d'une) pour solliciter le processeur des pods dès les premières secondes.

## Comment la pipeline s'y prend

Le job démarre l'API réelle avec les vrais services dont elle dépend, sans Docker ni Keycloak.

1. PostgreSQL et NATS démarrent comme services de GitLab.
2. Le script construit l'API.
3. Un faux fournisseur d'identité signe un jeton de test. Il crée aussi le flux NATS, comme le fait la modération.
4. L'API démarre et signale qu'elle est prête.
5. k6 lance le scénario avec le profil « ci » et écrit son résumé.

!!! note "À savoir"
    L'API vérifie toujours la signature, l'émetteur et le client du jeton. Seul le serveur qui signe est remplacé.
    Keycloak est un produit tiers : sa charge se mesure sur l'environnement de recette.

!!! note "À savoir"
    Le test s'adresse directement à l'API, sans passer par Traefik : ses mesures n'incluent donc ni le contrôle du jeton
    de l'ingress ni le déchiffrement HTTPS.

!!! note "À savoir"
    Le runner de la pipeline est une petite machine partagée. Le profil « ci » est donc plus léger que le profil
    complet. Ses résultats servent de garde-fou contre une régression, pas de mesure de capacité.

!!! note "À savoir"
    k6 envoie toutes ses demandes depuis une seule adresse IP. La limite de débit de l'API est donc relevée pour la
    durée du test.

## Test de montée en charge : `make charge` et `make vm-charge`

Le job `test:performance` mesure la rapidité de l'API, mais sur un seul processus, sans Kubernetes : il ne montre ni
l'ajout de pods ni la perte d'un pod. Le test de montée en charge le complète. Il vise l'application déployée sur
Kubernetes et prouve, en 2 minutes 30 environ, la montée en charge et la disponibilité.

| Commande | Cluster visé | Où tourne k6 | Prérequis |
|---|---|---|---|
| **`make charge`** | Minikube de l'ordinateur | Sur l'ordinateur | Application déployée, tunnel ouvert (`make tunnel`), k6 installé, `make metrics-server` |
| **`make vm-charge`** | Minikube de la VM | Dans la VM (installé par Ansible) | VM démarrée, application déployée. Aucun tunnel requis |

Les deux commandes, comme le job manuel `test:performance:scale`, lancent le même script, `scripts/scaling-test.sh` :

| Étape | Ce qui se passe | Attendu |
|---|---|---|
| **0. Préparation** | Verrou : un seul test à la fois sur le cluster. Résultats du test précédent effacés. Version testée (commit du dépôt) affichée et écrite dans `version.txt`. | Si un test est déjà en cours, arrêt immédiat. Lancé par la pipeline, un avertissement signale une version testée différente du commit de la pipeline. |
| **1. Vérifications** | Application joignable, metrics-server et autoscaler présents. | Sinon, arrêt immédiat avec la cause. |
| **2. Limites de débit levées** | Traefik et l'API passent de 200 requêtes par minute et par adresse à une limite très haute. | Les pods de l'API redémarrent une fois. Le script attend que metrics-server ait mesuré chacun d'eux : sans cela, l'autoscaler met plus d'une minute à réagir pendant la charge. |
| **3. Jeton** | Un membre de test est créé dans Keycloak, et le script obtient un vrai jeton de membre. | Jeton accepté par l'API. |
| **4. Charge** | k6, profil « montee » : 40 utilisateurs (réglable par `VUS`), jusqu'à 3 minutes : k6 est arrêté 30 secondes après la perte du pod. | L'autoscaler ajoute des pods (plus de 2). |
| **5. Perte d'un pod** | Un pod de l'API est supprimé dès que l'autoscaler en a ajouté un (attente de 2 minutes au plus : metrics-server peut être lent), puis 10 secondes plus tard. | Il est recréé, et les erreurs restent sous 1 %. |
| **6. Bilan et retour à la normale** | Pods au plus fort de la charge, p95, taux d'erreurs. Le membre de test est supprimé et les limites de débit sont rétablies, même en cas d'échec. | La commande échoue si un des attendus manque. |

**Pourquoi pas à chaque commit.**
En entreprise, ce test tourne dans un job de pipeline dédié, sur la recette, un cluster proche de la production : il
est planifié (chaque nuit ou chaque semaine) et lancé à la demande avant une mise en production ou un pic de
fréquentation. Il est trop long et trop dépendant de l'environnement pour tourner à chaque commit, et un lancement sur
un ordinateur ne sert qu'à mettre au point le script. Ici, le Minikube de la VM joue le rôle de la recette, et le job
**manuel** `test:performance:scale` s'y connecte en SSH pour lancer le même test. Il n'est pas planifié, parce que la VM
n'est pas allumée en permanence : il démarre sur un clic, n'allonge pas la pipeline et ne la bloque pas (voir
[Lancer le test de montée en charge](../deploiement/test-montee-en-charge.md)).

**Le jeton, sans rien saisir.**
L'API et Traefik n'acceptent que les jetons du client `pme-web`, l'interface, qui n'autorise que la connexion par le
navigateur. Pour la durée du test, le script crée dans Keycloak un membre de test, `charge-k6`, avec un mot de passe
aléatoire jamais affiché, et autorise la connexion directe sur `pme-web`. Il obtient ainsi un vrai jeton de membre, que
l'API vérifie comme les autres. À la fin, même en cas d'échec, il supprime le compte et retire l'autorisation. Il passe
par la ligne de commande d'administration de Keycloak, exécutée dans son pod, avec le compte administrateur du Secret
`pme-secrets`.

!!! warning "Attention"
    La connexion directe (envoi du mot de passe à Keycloak sans passer par sa page) est déconseillée en production.
    Elle n'est ouverte que pendant le test, sur l'environnement de démonstration. En recette, un client réservé aux
    tests de charge, avec ses propres droits, la remplacerait.

!!! note "À savoir"
    Les annonces déposées par k6 restent en base, en attente de modération, au nom du membre de test supprimé.

!!! note "À savoir"
    Les limites de débit protègent le site contre un client trop insistant. k6 envoie tout depuis une seule adresse :
    sans les lever, il serait bloqué au bout de quelques secondes, comme dans le job `test:performance`.

!!! tip "Astuce"
    Pendant le test, `make vm-hpa` (ou `make hpa`) et `make vm-k9s` (ou `make k9s`), dans d'autres terminaux, montrent
    en direct les pods ajoutés puis le pod recréé. Si l'autoscaler n'ajoute pas de pod, relancer avec plus
    d'utilisateurs : `make vm-charge VUS=60` ou `make charge VUS=60`.

## Quand il se lance

- `test:performance` : sur la branche principale, à chaque pipeline.
- Test de montée en charge : à la demande, avec `make charge` ou `make vm-charge`, ou par le job manuel
  `test:performance:scale` de la pipeline, qui ne démarre que sur un clic et ne bloque ni la pipeline ni la release.

## Où voir le résultat

- **Log du job** : le résumé de k6, avec chaque seuil marqué réussi ou échoué.
- **Artefacts du job** : `summary.json` (mesures de k6), `api.log` et `environment.log`, conservés une semaine.
- **Statut de la pipeline** : le job échoue, avec le code de sortie 99, si un seuil est dépassé.
- **Test de montée en charge** : le terminal (ou le log du job manuel) affiche l'évolution des pods et de la charge
  toutes les 5 secondes, puis le bilan. Le job manuel conserve `scaling-results/` en artefact pendant une semaine. `scaling-results/` contient `summary.json`, `hpa.log`, `k6.log` et `version.txt` (version testée), et rien d'un test précédent. Un échec signale la cause : seuils de k6,
  autoscaler qui ne réagit pas, ou pod non recréé.
- **En cas d'échec avant ou pendant le test** (service injoignable, identifiants refusés, API qui ne démarre pas) : le log du job affiche la fin de `environment.log` (faux Keycloak et flux NATS), puis celle de `api.log`.

!!! warning "Attention"
    Le jeton de test n'est jamais publié dans les artefacts.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`tests/performance/load.js`** | Scénario de charge : profils, contrôles et seuils. |
| **`tests/performance/common.js`** | Fonctions partagées : connexion, dépôt et lecture des annonces. |
| **`tests/performance/support/`**<br>**`ci-environment.cjs`** | Faux fournisseur d'identité et création du flux NATS. |
| **`scripts/perf-ci.sh`** | Orchestre le test dans la pipeline : API, jeton, k6. |
| **`scripts/scaling-test.sh`** | Test de montée en charge sur le cluster : limites de débit, charge, perte d'un pod, bilan. |
| **`.gitlab-ci.yml`** | Définit le job `test:performance` et ses services. |

## Commandes essentielles

À lancer depuis le dossier du projet, Docker démarré et k6 installé.

| Commande | Description |
|---|---|
| **`make test-perf`** | Rejoue le job `test:performance` : PostgreSQL et NATS jetables, API réelle, profil « ci ». |
| **`make charge`** | Test de montée en charge sur le Minikube de l'ordinateur (tunnel ouvert, k6 installé). Le jeton est demandé sans être affiché. |
| **`make vm-charge`** | Le même test sur la VM, lancé depuis l'ordinateur. |
| **Job `test:performance:scale`** | Le même test sur la VM, lancé par un clic sur ▶ dans la pipeline GitLab. |

Les résultats sont écrits dans `perf-results/` (`summary.json`, `api.log`). Les conteneurs sont supprimés à la fin, même si un seuil est dépassé.
Ceux du test de montée en charge sont dans `scaling-results/`, sur l'ordinateur ou sur la VM selon la commande.

!!! tip "Astuce"
    Avant de pousser un changement qui touche le dépôt d'annonce, `make test-perf` rejoue le job en local : un seuil
    dépassé se découvre alors sans attendre la pipeline.

## Pour aller plus loin

- [Lancer le test de montée en charge](../deploiement/test-montee-en-charge.md) : pas à pas, à la main ou depuis la pipeline
- [Fiche k6 du projet](../outils/k6.md)
- [Documentation de k6](https://grafana.com/docs/k6/latest/)
- [Seuils dans k6](https://grafana.com/docs/k6/latest/using-k6/thresholds/)
