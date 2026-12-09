# Fonctionnement de la pipeline

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Explique quand la pipeline se lance, comment elle reste rapide et économe, et comment lire ses résultats |
| **Configuration** | Le fichier `.gitlab-ci.yml`, à la racine du dépôt |
| **Déclencheur** | Chaque commit ou fusion sur la branche principale |
| **Quota** | 400 minutes de calcul par mois sur les runners partagés de l'offre gratuite de GitLab, non décomptées sur un runner auto-hébergé |

## Description

Cette page explique quand la pipeline se lance, comment elle reste rapide et économe, et comment lire ses résultats.

**Le problème qu'elle résout.**
Chaque pipeline consomme du temps de calcul, et le quota gratuit de GitLab est de 400 minutes par mois. Sans règles, ce quota s'épuiserait vite et les résultats arriveraient tard. Chaque règle ci-dessous sert à ne pas gaspiller ce quota. Le projet peut aussi exécuter ses jobs sur un runner auto-hébergé, qui ne consomme pas ce quota : voir [Runner GitLab auto-hébergé](runner-auto-heberge.md).

**Comment elle fonctionne.**
Les règles de déclenchement, les optimisations (cache, jobs indépendants, annulation automatique) et les limites de durée sont décrites dans les rubriques suivantes, suivies de la façon de lire un résultat et de dépanner une pipeline.

**Définitions**

| Terme | Définition |
|---|---|
| **Cache** | dossier conservé d'un job à l'autre, comme les paquets npm déjà téléchargés. |
| **Job indépendant** | job qui ne dépend d'aucun autre et démarre tout de suite. |
| **Job interruptible** | job qu'un nouveau commit peut annuler. |
| **Quota** | nombre de minutes de calcul offertes chaque mois par GitLab. |
| **Règle de déclenchement** | condition qui décide si un job se lance. |

## Déclenchement

La pipeline ne se lance que sur la branche principale. Un commit sur une autre branche ne déclenche rien.

Ensuite, **tous les jobs se lancent à chaque pipeline**, quels que soient les fichiers modifiés, à une seule exception :
`test:performance:scale`, un job manuel qui attend un clic (le test de montée en charge sur la VM de démonstration). Il
n'entre pas dans le verdict : il ne bloque ni la pipeline ni la release. Une pipeline donne donc toujours le tableau
complet des contrôles, ce qui rend le résultat lisible d'un coup d'œil et simple à présenter.

Ce choix a un coût : chaque pipeline consomme le temps de tous les jobs. Il est compensé par la rapidité de chaque job
(voir les optimisations ci-dessous) et par l'annulation automatique d'une pipeline devenue obsolète.

!!! tip "Astuce"
    Ajouter `[skip ci]` dans le message d'un commit empêche toute pipeline pour ce commit. À éviter sur la fusion
    finale dans la branche principale, sinon les contrôles ne se lancent pas.

!!! note "À savoir"
    Les jobs n'attendent pas les uns les autres, sauf `quality:sonar`, qui attend les rapports de couverture des tests
    unitaires, et la chaîne des images : `build:images`, puis `test:image` et `test:security:images`, puis
    `publish:images`, puis `sign:images`. Le job `release` attend, lui, tous les autres. La durée d'une pipeline est donc celle de sa chaîne la plus longue, celle des images, plus celle du job `release`.

## Optimisations

| Technique | Effet |
|---|---|
| **Jobs indépendants** | Les jobs démarrent ensemble, sauf Sonar et la chaîne des images. La durée est celle de la chaîne la plus longue. |
| **Cache des paquets npm** | Un cache partagé par le module commun, l'API et la modération (un seul `npm ci` à la racine), un autre pour l'interface. Ils sont renouvelés quand `package-lock.json` change. |
| **Lint en parallèle** | Le lint du code tourne en 4 jobs (un par module) et le lint YAML en 1 job, tous indépendants. Les 4 jobs du lint du code partagent un cache npm. |
| **Clonage minimal** | Seul le dernier commit est récupéré. Sonar et `release` récupèrent tout l'historique. |
| **Artefacts légers** | Seul le fichier de couverture utile est conservé, pas le rapport HTML. |
| **Compression rapide** | Les archives de cache et d'artefacts se compressent vite plutôt que petit. |
| **Un seul Docker pour l'intégration** | L'API et la modération partagent un démarrage de Docker-in-Docker. |
| **Miroir d'images** | PostgreSQL, NATS et Garage sont téléchargés depuis le miroir de Google. |
| **Construction parallèle** | Les trois images sont construites en même temps avec BuildKit, dans un seul job (`build:images`). |
| **Cache de construction** | Les couches des images (notamment `npm ci`) sont conservées dans le registre GitLab, dans les dépôts `cache/`. Une couche n'est reconstruite que si ses fichiers changent. La couche `apk upgrade` des trois images est renouvelée chaque jour, pour recevoir les correctifs du système. |
| **Images de base épinglées** | Les Dockerfile désignent `node` et `nginx-unprivileged` par leur empreinte (`@sha256:…`) et non par leur seule étiquette. Une mise à jour de l'image sur Docker Hub ne vide donc pas le cache de construction. |
| **Dépendances de production à part** | Dans les Dockerfile de l'API et de la modération, les dépendances de production sont installées dans une étape dédiée, mise en cache tant que `package-lock.json` ne change pas. |
| **Images officielles pour Trivy, Hadolint, gitleaks et ZAP** | Ces outils sont tirés de leur registre d'images, sans téléchargement depuis GitHub : moins de temps perdu et pas de panne due à ce site. Leur image est épinglée par son empreinte. |
| **Contrôles parallèles** | Les contrôles de structure (`test:image`) et les analyses de failles (`test:security:images`) tournent en même temps, dans deux jobs. Dans `test:image`, les trois images sont contrôlées ensemble. Trivy les analyse l'une après l'autre, car plusieurs Trivy en parallèle se disputent le verrou de son cache. |
| **Annulation automatique** | Un nouveau commit annule la pipeline devenue inutile. |

## Fiabilité

- Un job s'arrête après 5 minutes, ce qui protège le quota contre un blocage. `build:images`, qui construit trois images, dispose de 6 minutes.
- Un job n'est relancé qu'en cas de panne du runner ou de l'API de GitLab, jamais après un test échoué.
- Les versions de Trivy, Hadolint, gitleaks, ZAP, container-structure-test et k6 sont fixées. Trivy, Hadolint, gitleaks et ZAP sont lancés depuis leur image officielle, désignée par son empreinte : une étiquette Docker peut être réécrite, pas une empreinte. container-structure-test et k6 sont téléchargés, chacun vérifié par sa somme de contrôle, avec trois nouvelles tentatives si le téléchargement échoue.
- Les mots de passe de test de la pipeline sont jetables : leurs services disparaissent à la fin du job.

## Quota

La durée d'une pipeline est celle de sa chaîne la plus longue. Le quota, lui, compte la **somme** des durées de tous les
jobs, car chaque job est facturé pour son temps d'exécution. Comme tous les jobs tournent à chaque pipeline, il vaut mieux
grouper les modifications en peu de commits plutôt que d'en pousser de nombreux petits. Les 4 jobs `lint:code` font
chacun un `npm ci` : ils ajoutent quelques minutes de calcul par pipeline, sans allonger sa durée.

Un runner auto-hébergé n'est pas soumis à ce quota : ses jobs ne sont pas décomptés. En contrepartie, la durée de la pipeline
dépend de la machine et de sa connexion à internet. Sur un ordinateur portable, une pipeline complète dure environ
7 minutes, contre 2 à 3 minutes sur les runners partagés. Voir [Runner GitLab auto-hébergé](runner-auto-heberge.md).

!!! warning "Attention"
    Le job `build:images` est le plus long. Cache de construction vide ou périmé (premier passage, `package-lock.json`
    modifié, empreinte d'image de base changée), il dépasse sa limite de 6 minutes. Cache rempli, il dure 2 à 3 minutes.
    Si le job échoue sur le délai, relancer **ce seul job** (`Retry`) : le cache est alors rempli. Avant une démonstration,
    vérifier qu'un pipeline complet est passé en moins de 6 minutes pour ce job.

    Pour mettre à jour une image de base : `docker buildx imagetools inspect node:24-alpine` (ligne `Digest`), puis
    remplacer l'empreinte dans les Dockerfile de l'API et de la modération. Pour l'interface, même démarche avec
    `nginx/nginx-unprivileged:<version>-alpine`. Le premier pipeline suivant reconstruit tout (cache vide), le second est
    rapide.

    Pour changer de version de Trivy ou de Hadolint : `docker buildx imagetools inspect aquasec/trivy:<version>` ou
    `hadolint/hadolint:v<version>-alpine`, puis mettre à jour la version et l'empreinte dans `.gitlab-ci.yml`.

## Lire un résultat

1. Dans GitLab, ouvrir **Build**, puis **Pipelines**.
2. Cliquer sur la pipeline du commit. Chaque job y apparaît avec son statut.
3. Cliquer sur un job pour lire ses logs.
4. Ouvrir l'onglet **Tests** de la pipeline pour voir chaque test unitaire et d'intégration.
5. Télécharger les artefacts d'un job depuis le panneau de droite : rapports k6, rapports Trivy, couverture.
6. Ouvrir le lien SonarCloud des logs du job `quality:sonar` pour le détail de la qualité.

| Statut | Signification |
|---|---|
| **Réussi (vert)** | Tous les contrôles sont passés. |
| **Avertissement (orange)** | Un job toléré a échoué : `test:dast` (scan ZAP) ou le job manuel `test:performance:scale`. Tous les autres contrôles sont bloquants. |
| **Échoué (rouge)** | Un contrôle obligatoire a échoué. |
| **Manuel (gris)** | Le job attend un clic pour se lancer. Seul `test:performance:scale` l'est : voir [Lancer le test de montée en charge](../deploiement/test-montee-en-charge.md). |

## Dépannage

| Symptôme | Cause probable et action |
|---|---|
| **Aucune pipeline après un push** | Branche autre que la principale, ou `[skip ci]` dans le message. |
| **`quality:sonar` refuse la branche** | L'offre gratuite n'analyse que la branche principale. |
| **Un job est vert, mais son contrôle s'est arrêté en route** | Un bloc du script se terminait par `exit`, ce qui arrête tout le script avec succès. Ne jamais utiliser `exit` dans le script d'un job, mais `test "$status" -eq 0`. |
| **`test:security:images` échoue sur Trivy** | Une faille grave est corrigeable : mettre à jour la dépendance ou l'image de base, sinon l'excuser dans `.trivyignore`. |
| **`test:security:images` signale une faille du système (Alpine, nginx)** | L'image de base est en retard. Les paquets Alpine sont mis à jour chaque jour à la construction. Pour nginx, la correction vient d'une nouvelle version de l'image de base : changer la version et l'empreinte dans `frontend/Dockerfile`. |
| **`build:images` dépasse 6 minutes** | Le cache de construction est vide ou périmé : relancer le job (`Retry`). |
| **`test:image` ou `container-structure-test` échoue au téléchargement** | GitHub a refusé la requête : le téléchargement est déjà retenté trois fois, relancer le job. |
| **`lint:code` échoue sur une complexité** | Une fonction dépasse 10 (cyclomatique) ou 15 (cognitive) : la découper. Voir [Lint du code](lint-code.md). |
| **`lint:commits` échoue** | Un message de commit de l'envoi est hors format : lire la règle citée dans le log. Voir [Convention de commits](convention-commits.md). |
| **`lint:yaml` échoue sur `new-line-at-end-of-file`** | Un fichier YAML ne se termine pas par un retour à la ligne : en ajouter un. Voir [Lint YAML](lint-yaml.md). |
| **`test:integration` dépasse le délai** | Le téléchargement des images est lent : relancer le job. |
| **`test:performance` sort avec le code 99** | Un seuil k6 est dépassé : lire le résumé et `api.log`. |
| **`test:dast` est orange** | Le job est non bloquant : ouvrir les artefacts `zap-reports/` (rapports HTML). Un message « `/zap/wrk` is not mounted » ou « API injoignable » signale un problème de démarrage, pas une faille. |
| **`release` échoue sur `EINVALIDGITLABTOKEN` ou `EGITNOPERMISSION`** | Le jeton `GITLAB_TOKEN` est absent, expiré ou n'a pas le droit de pousser sur la branche principale. Voir [Versions et release](versions-et-release.md). |
| **Un test passe en local mais échoue en pipeline** | Vérifier la version de Node (24) et que `npm ci` reproduit les dépendances. |

## Variables CI/CD

| Variable | Rôle |
|---|---|
| **`SONAR_TOKEN`** | Jeton d'accès à SonarCloud. Elle est masquée dans les logs. |
| **`SONAR_HOST_URL`** | Adresse de SonarCloud : `https://sonarcloud.io`. |
| **`GITLAB_TOKEN`** | Jeton d'accès personnel (*Legacy*) utilisé par le job `release` (droits `api` et `write_repository`) pour pousser le tag et `CHANGELOG.md`, et créer la release. Protégée et masquée. Il expire : noter sa date de renouvellement. Voir [Versions et release](versions-et-release.md). |
| **`RELEASE_DRY_RUN`** | Facultative. À `true` dans une pipeline lancée à la main, le job `release` calcule la version sans rien créer. |

## Pour aller plus loin

- [Fichier de la pipeline sur GitLab](https://gitlab.com/kitaah/pme/-/blob/main/.gitlab-ci.yml)
- [Règles de déclenchement dans GitLab CI/CD](https://docs.gitlab.com/ci/jobs/job_rules/)
- [Quota de minutes de calcul de GitLab](https://docs.gitlab.com/ci/pipelines/compute_minutes/)
- [Runner GitLab auto-hébergé](runner-auto-heberge.md)
