// Test de charge : des utilisateurs virtuels deposent des annonces et consultent les leurs.
//
// Trois profils, meme scenario et memes seuils :
//   - complet (defaut) : 20 utilisateurs virtuels, 1 min 45.
//   - ci (PROFILE=ci) : 10 utilisateurs virtuels, 1 min, sur l'API demarree dans le pipeline (scripts/perf-ci.sh).
//   - montee (PROFILE=montee) : test de montee en charge sur le cluster (make charge, make vm-charge), 3 min au plus (DURATION), arrete plus tot par le script. Charge
//     forte d'emblee (VUS utilisateurs, 40 par defaut, pause courte) pour que l'autoscaler ajoute des pods en moins
//     d'une minute ; la duree tient dans la validite d'un jeton Keycloak (5 minutes).
//
// Les seuils font echouer la commande (code de sortie 99) : le test est directement exploitable en CI.
import { check, sleep } from 'k6';
import { createListing, login, myListings } from './common.js';

const PROFILES = {
  complet: [
    { duration: '30s', target: 20 },
    { duration: '1m', target: 20 },
    { duration: '15s', target: 0 },
  ],
  ci: [
    { duration: '10s', target: 10 },
    { duration: '40s', target: 10 },
    { duration: '10s', target: 0 },
  ],
  montee: [
    { duration: '10s', target: Number(__ENV.VUS || 40) },
    { duration: __ENV.DURATION || '1m10s', target: Number(__ENV.VUS || 40) },
    { duration: '5s', target: 0 },
  ],
};

const PROFILE = __ENV.PROFILE || 'complet';
/** Pause entre deux requetes d'un utilisateur virtuel : courte en montee en charge, pour solliciter le processeur. */
const THINK_TIME = Number(__ENV.THINK_TIME || (PROFILE === 'montee' ? 0.2 : 1));

/**
 * Temps de reponse vise : 500 ms pour le p95. En montee en charge, la charge depasse volontairement la capacite des
 * pods de depart jusqu'a ce que l'autoscaler en ajoute : la latence de cette phase de saturation est attendue. Le seuil
 * y est donc de 1 s, et ce sont les erreurs (moins de 1 %, perte d'un pod comprise) qui jugent la disponibilite.
 */
const P95_MS = PROFILE === 'montee' ? 1000 : 500;

export const options = {
  stages: PROFILES[PROFILE],
  thresholds: {
    http_req_failed: ['rate<0.01'], // moins de 1 % d'erreurs HTTP
    'http_req_duration{name:create_listing}': [`p(95)<${P95_MS}`], // 95 % des depots sous le seuil
    'http_req_duration{name:my_listings}': [`p(95)<${P95_MS}`],
    checks: ['rate>0.99'],
  },
};

// Jeton lu dans l'environnement, une fois par utilisateur virtuel. Pas de fonction setup() : k6 ecrirait sa valeur de
// retour (setup_data) dans summary.json, publie en artefact, et le jeton s'y retrouverait en clair.
const TOKEN = login();

export default function () {
  const created = createListing(TOKEN);
  check(created, {
    'depot : 201': (r) => r.status === 201,
    'depot : statut en attente de moderation': (r) => r.status === 201 && r.json('status') === 'PENDING_MODERATION',
  });
  sleep(THINK_TIME);

  const mine = myListings(TOKEN);
  check(mine, { 'mes annonces : 200': (r) => r.status === 200 });
  sleep(THINK_TIME);
}
