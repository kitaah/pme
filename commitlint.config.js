// Convention de commits du projet : Conventional Commits 1.0.0 (https://www.conventionalcommits.org/fr/v1.0.0/).
// Format : type(portee): description. Verifie a chaque `git commit` (hook .husky/commit-msg) et par le job lint:commits.
// Types : ceux de @commitlint/config-conventional (feat, fix, docs, refactor, test, ci, build, chore, perf, style, revert).
// Portee facultative ; quand elle est donnee, elle doit appartenir a la liste ci-dessous.
// La version suivante est calculee a partir de ces messages par semantic-release (job release, .releaserc.json).
module.exports = {
  extends: ['@commitlint/config-conventional'],
  rules: {
    'scope-enum': [
      2,
      'always',
      [
        'api', // service API (NestJS)
        'moderation', // service de moderation
        'frontend', // interface React
        'common', // module commun libs/common
        'k8s', // manifestes Kubernetes, ingress, Istio, outils du cluster
        'ci', // pipeline GitLab CI
        'docs', // documentation MkDocs et README
        'ansible', // deploiement sur la VM
        'deps', // mises a jour de dependances
        'release', // commits crees par semantic-release
      ],
    ],
  },
};
