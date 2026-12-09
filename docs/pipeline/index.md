# Pipeline CI/CD

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Vérifie automatiquement la qualité du code et des images à chaque modification de la branche principale, publie les images vérifiées dans le registre GitLab, puis crée la version du projet |
| **Plateforme** | GitLab CI/CD, offre gratuite (400 minutes de calcul par mois sur les runners partagés), configurée par le fichier `.gitlab-ci.yml` à la racine du dépôt. Les jobs peuvent aussi tourner sur un [runner auto-hébergé](runner-auto-heberge.md), non décompté |
| **Déclencheur** | Chaque commit ou fusion sur la branche principale (`main`) |
| **Durée visée** | Moins de 5 minutes par pipeline sur les runners partagés (environ 7 minutes sur le runner auto-hébergé d'un ordinateur portable), chaque job étant limité à 5 minutes (6 pour la construction des images) |
| **Nombre de jobs** | 25 jobs automatiques, répartis en 16 familles, et 1 job manuel |

## Description

Une **pipeline** est une suite de tâches que GitLab lance seul, sans intervention humaine. Chaque tâche s'appelle un
**job**. Chaque job démarre dans un conteneur neuf, fait un contrôle précis, puis publie son résultat. Si un contrôle
échoue, la pipeline devient rouge et l'équipe le voit tout de suite.

**Le problème : des contrôles qui dépendent de la mémoire.**
Avant chaque mise en ligne, il faudrait relancer les tests, vérifier les images, relire les dépendances, mesurer la
vitesse de l'API. Réalisés à la main, ces contrôles sont longs, et chacun finit par en oublier un quand le temps manque.
Une régression passe alors inaperçue jusqu'à ce qu'un membre la rencontre. La pipeline remplace la mémoire par une
procédure : les mêmes contrôles, dans les mêmes conditions, à chaque modification.

**Ce qu'elle vérifie.**
Treize choses : les messages de commit respectent la convention, le code est bien écrit et sa complexité reste sous les seuils, les fichiers YAML sont valides, le code se
comporte comme prévu, les services fonctionnent ensemble, les Dockerfile respectent les bonnes pratiques, les
dépendances sont sûres, aucun secret n'est oublié dans le code, les images Docker du projet sont sûres, celles d'Istio et
les autres images tierces aussi, l'API reste rapide, et l'application lancée n'expose pas d'alerte de sécurité visible (scan passif ZAP). Une
quatorzième analyse note la qualité générale du code. Les images sont construites une seule fois, contrôlées (structure et failles), puis publiées dans le registre de GitLab : la publication n'a lieu que si les deux contrôles réussissent.

**Pourquoi créer une version.**
Une fois tous les contrôles réussis, un dernier job calcule le numéro de version d'après les messages de commit, pose un tag Git, crée la release GitLab et met à jour le journal des changements (`CHANGELOG.md`). Personne n'a à choisir un numéro à la main, et chaque version désigne un code qui a passé tous les contrôles. Voir la page [Versions et release](versions-et-release.md).

**Pourquoi publier les images.**
Cette publication apporte quatre bénéfices. Chaque image est liée à un commit précis, donc traçable. L'image déployée est
celle qui a été vérifiée, pas une reconstruction. En cas de problème, on revient à la version précédente sans rien
reconstruire. Enfin, la pipeline fournit un résultat prêt à déployer, ce qui prépare la livraison continue.

**Définitions**

| Terme | Définition |
|---|---|
| **Artefact** | Fichier produit par un job et conservé, comme un rapport de tests. |
| **Job** | Tâche de la pipeline, par exemple « lancer les tests de l'API ». |
| **Pipeline** | Ensemble des jobs lancés pour un commit. |
| **Runner** | Machine qui exécute les jobs : celle de GitLab, ou un ordinateur de l'équipe (voir [Runner GitLab auto-hébergé](runner-auto-heberge.md)). |
| **Seuil** | Limite à respecter, par exemple une couverture minimale. Si elle n'est pas atteinte, le job échoue. |

## Rôle dans le projet

- Elle contrôle chaque exigence de qualité du projet par au moins un test. Voir la page [Exigences qualité](exigences-qualite.md).
- Elle empêche une régression d'arriver sur la branche principale sans que l'équipe la voie.
- Elle garde une trace de chaque contrôle : rapports de tests, couverture, analyse des vulnérabilités.
- Elle publie les images vérifiées, prêtes à être déployées.
- Elle crée la version du projet (tag, release et journal des changements) quand tous les contrôles ont réussi.
- Sans elle, les contrôles dépendraient de la mémoire de chaque développeur.

Les jobs démarrent ensemble, sans attendre les autres, à trois exceptions près. L'analyse SonarCloud attend les rapports
de couverture des tests unitaires. Les images suivent une chaîne : construction, puis contrôles de structure et de
failles en parallèle, avec le scan dynamique ZAP, puis publication. Enfin, le job `release` attend que tous les autres aient réussi. La durée de la
pipeline est donc celle de la plus longue de ces chaînes, en pratique celle des images, plus celle du job `release`.

```d2
vars: {
  d2-config: {
    layout-engine: elk
    theme-id: 5
    pad: 8
  }
}
direction: right

# Mise en forme commune : texte lisible à la largeur de la page, angles arrondis
classes: {
  boite: {
    style: {
      font-size: 24
      border-radius: 12
    }
  }
}

commit: "Commit\nsur main" {class: boite}

jobs: "Jobs lancés ensemble" {
  grid-columns: 2
  unitaires: "Tests unitaires\n4 jobs" {class: boite}
  lintcode: "Lint du code\n4 jobs" {class: boite}
  lintyaml: "Lint YAML" {class: boite}
  lintcommits: "Lint des\nmessages de commit" {class: boite}
  hadolint: "Contrôle des\nDockerfile" {class: boite}
  secrets: "Recherche\nde secrets" {class: boite}
  dependances: "Analyse des\ndépendances" {class: boite}
  istio: "Analyse des\nimages d'Istio" {class: boite}
  tierces: "Analyse des\nimages tierces" {class: boite}
  integration: "Tests\nd'intégration" {class: boite}
  performance: "Tests de\nperformance" {class: boite}
}

dast: "Scan dynamique\nOWASP ZAP" {class: boite}
sonar: "Analyse SonarCloud\nqualité et couverture" {class: boite}
construction: "Construction\ndes images" {class: boite}
controles: "Contrôles des images\nstructure et failles" {class: boite}
publication: "Publication\ndes images" {class: boite}
release: "Release\nversion et tag" {class: boite}

commit -> jobs
commit -> construction
jobs.unitaires -> sonar: "rapports de\ncouverture"
construction -> controles: "images\nconstruites"
construction -> dast: "images\nconstruites"
controles -> publication: "images\ncontrôlées"
publication -> release: "tous les jobs\nont réussi"
```

## Les jobs

Tous ces jobs tournent à **chaque** pipeline, quels que soient les fichiers modifiés par le commit : aucun n'est lancé à la main, sauf `test:performance:scale`, signalé dans le tableau.

| Job | Ce qu'il contrôle |
|---|---|
| **`test:unit:common`** | Les 64 tests unitaires du module commun et leur couverture. |
| **`test:unit:api`** | Les 132 tests unitaires de l'API. |
| **`test:unit:moderation-service`** | Les 50 tests unitaires du service de modération. |
| **`test:unit:frontend`** | Les 147 tests unitaires de l'interface. |
| **`quality:sonar`** | La qualité du code, la couverture et les doublons. |
| **`lint:code`** | 4 jobs, un par module : ESLint (complexité cyclomatique de 10 au plus, cognitive de 15 au plus), typage `tsc` et mise en forme Prettier. |
| **`lint:yaml`** | Les fichiers YAML : manifestes Kubernetes, tests d'images et pipeline. |
| **`lint:dockerfile`** | Les bonnes pratiques des 4 Dockerfile du projet. |
| **`lint:commits`** | Le format des messages de commit de l'envoi (Conventional Commits), indispensable au calcul de la version. |
| **`test:integration`** | Les 41 tests avec une vraie base, un vrai broker et un vrai stockage, dont ceux des critères d'acceptation. |
| **`test:security:secrets`** | Les secrets oubliés dans le code (clés, jetons, mots de passe), avec [gitleaks](recherche-secrets.md) et les règles de `.gitleaks.toml`. Le job échoue sur le premier secret trouvé ; sa valeur est masquée dans le journal et dans le rapport. |
| **`test:security:dependencies`** | Les failles connues dans les dépendances, devDependencies comprises. |
| **`test:security:istio`** | Les failles connues dans les 3 images d'Istio. Le job échoue sur une faille CRITICAL corrigeable. |
| **`test:security:third-party`** | Les failles connues dans les images tierces des manifestes `k8s/` (PostgreSQL, Keycloak, NATS, Grafana…), ainsi que Traefik et cert-manager, installés hors de `k8s/`. Le job échoue sur une faille CRITICAL corrigeable. |
| **`build:images`** | La construction des 3 images, une seule fois, déposées dans le registre sous une étiquette de travail. |
| **`test:image`** | La structure des 3 images : 24 contrôles. Attend `build:images`. |
| **`test:security:images`** | Les failles connues dans les 3 images. Attend `build:images` et tourne en même temps que `test:image`. |
| **`publish:images`** | La publication des 3 images contrôlées, avec l'étiquette définitive. Attend `test:image` et `test:security:images`. |
| **`sign:images`** | La signature des 3 images publiées (Cosign, sans clé), puis la vérification des signatures. Attend `publish:images`. |
| **`test:performance`** | La rapidité de l'API sous charge. |
| **`test:performance:scale`** | Job **manuel**, lancé par un clic : le test de montée en charge sur la VM (ajout de pods par l'autoscaler, perte d'un pod). Il ne bloque ni la pipeline ni la release. Voir [Lancer le test de montée en charge](../deploiement/test-montee-en-charge.md). |
| **`test:dast`** | Le scan passif de l'API et de l'interface lancées avec leurs services (OWASP ZAP) : en-têtes, cookies, fuites d'information. Non bloquant. Attend `build:images`. |
| **`release`** | Le calcul de la version d'après les commits, puis le tag Git, la release GitLab et `CHANGELOG.md`. Attend tous les autres jobs. |

Les noms suivent la forme `<famille>:<détail>` : `lint:` pour les analyses statiques, `test:` pour les tests (unitaires,
intégration, images, sécurité, performance), `build:`, `publish:` et `sign:` pour les images, `quality:` pour l'analyse SonarCloud. Le job `release` n'a pas de détail : il est seul de sa famille.

## Principes de conception

| Principe | Application |
|---|---|
| **Indépendance** | Les jobs n'ont pas de dépendance entre eux, sauf Sonar, la chaîne des images et le job `release`, qui attend tous les autres. |
| **Économie** | Les couches des images sont mises en cache dans le registre. Les images sont construites une seule fois, puis réutilisées par les contrôles et la publication. |
| **Reproductibilité** | Chaque outil a une version précise. Trivy, Hadolint, gitleaks et ZAP sont lancés depuis leur image officielle, désignée par son empreinte (`@sha256:…`). Les deux programmes encore téléchargés, container-structure-test et k6, sont vérifiés par leur somme de contrôle. |
| **Traçabilité** | Les rapports sont conservés une semaine dans GitLab. |
| **Sobriété** | Un nouveau commit annule la pipeline devenue inutile. Un job s'arrête après 5 minutes, 6 pour `build:images`. |
| **Fiabilité** | Un job n'est relancé qu'en cas de panne du runner, jamais après un échec de test. |

Le détail de ces règles se trouve dans la page [Fonctionnement](fonctionnement.md).

## Les pages de cette section

| Page | Ce qu'on y trouve |
|---|---|
| **[Exigences qualité](exigences-qualite.md)** | Les exigences du projet et le test qui prouve chacune. |
| **[Fonctionnement](fonctionnement.md)** | Déclenchement, optimisations, quota et lecture des résultats. |
| **[Tests unitaires](tests-unitaires.md)** | La liste des 393 tests unitaires. |
| **[Tests d'intégration](tests-integration.md)** | La liste des 41 tests d'intégration et des critères d'acceptation qu'ils vérifient. |
| **[Lint du code](lint-code.md)** | ESLint, complexité, typage et mise en forme des 4 modules. |
| **[Lint YAML](lint-yaml.md)** | Les règles yamllint appliquées aux fichiers YAML. |
| **[Convention de commits](convention-commits.md)** | Le format des messages de commit, ses types, ses portées, et sa vérification. |
| **[Contrôle des Dockerfile](controle-dockerfile.md)** | Les règles Hadolint appliquées aux 4 Dockerfile. |
| **[Recherche de secrets](recherche-secrets.md)** | La recherche gitleaks des secrets oubliés dans le code, et ses exceptions. |
| **[Analyse des dépendances](analyse-dependances.md)** | La recherche de failles dans les `package-lock.json` et dans les images d'Istio. |
| **[Tests des images Docker](tests-images.md)** | La construction des images, les 24 contrôles de structure et l'analyse Trivy. |
| **[Publication des images](publication-images.md)** | Le dépôt des images vérifiées dans le registre GitLab. |
| **[Tests de performance](tests-performance.md)** | Les scénarios k6 et leurs seuils. |
| **[Tests dynamiques de sécurité (ZAP)](tests-dynamiques.md)** | Le scan passif de l'application en marche (OWASP ZAP) dans la pipeline, et les scans prévus sur la recette. |
| **[Analyse SonarCloud](analyse-sonarcloud.md)** | La Quality Gate et ses résultats. |
| **[Versions et release](versions-et-release.md)** | Le calcul de la version, le tag, la release GitLab et le journal des changements. |
| **[Runner GitLab auto-hébergé](runner-auto-heberge.md)** | L'installation d'un runner sur un ordinateur de l'équipe pour ne plus consommer le quota de 400 minutes, ses réglages, et comment le désactiver. |

## Contrôles prévus

D'autres contrôles existent déjà sur l'ordinateur de chaque développeur. Ils seront ajoutés à la pipeline, un par un.
Le lint du code, la complexité, la mise en forme, le lint YAML et la recherche de secrets (gitleaks) y sont déjà.

| Contrôle | Commande locale |
|---|---|
| **Manifestes Kubernetes (kubeconform)** | `make lint-k8s` |
| **Dépendances vulnérables (npm audit)** | `make audit` |
| **Tous les contrôles, y compris ceux déjà dans la pipeline** | `make quality` |

Le **scan dynamique OWASP ZAP** est présent à son premier niveau (scan passif, sans Keycloak, non bloquant). Ses niveaux
suivants, l'API authentifiée et le scan actif, sont prévus sur un environnement de recette déployé avec Keycloak. Voir la page
[Tests dynamiques de sécurité](tests-dynamiques.md).

!!! note "À savoir"
    La pipeline ne trie pas les commits selon les fichiers modifiés : un commit qui ne touche que la documentation
    lance les vingt-cinq jobs et consomme du quota comme n'importe quel autre. Grouper les retouches de documentation en
    un seul commit reste donc la façon la plus simple d'économiser des minutes.

!!! warning "Attention"
    La pipeline ne se lance que sur la branche principale. Un commit poussé sur une autre branche n'est contrôlé par
    aucun job : lancer les commandes locales avant de fusionner.

!!! tip "Astuce"
    Chaque contrôle de la pipeline a son équivalent sur l'ordinateur, à lancer avant d'envoyer le code. Cela évite un
    aller-retour de plusieurs minutes et économise le quota mensuel. Les commandes sont listées dans la fiche
    [GitLab CI](../outils/gitlab-ci.md).

## Pour aller plus loin

- [Fichier de la pipeline sur GitLab](https://gitlab.com/kitaah/pme/-/blob/main/.gitlab-ci.yml)
- [Documentation de GitLab CI/CD](https://docs.gitlab.com/ci/)
- [Fiche GitLab CI du projet](../outils/gitlab-ci.md)
