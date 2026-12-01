# Tests des images Docker

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Construit les trois images, puis vérifie qu'elles sont conformes et sûres |
| **Jobs** | `build:images` (construction), `test:image` (structure) et `test:security:images` (failles) |
| **Outils** | BuildKit, container-structure-test 1.19.3 et Trivy 0.71.2 |
| **Déclencheur** | Chaque pipeline, sur la branche principale |
| **Durée** | Construction : 2 à 3 minutes avec le cache de construction rempli, limite fixée à 6 minutes. Les deux contrôles ont une limite de 5 minutes. |

## Description

Les tests des images vérifient que les trois images livrées sont conformes et sûres : elles ne tournent pas en administrateur, ne contiennent ni secret ni outil de développement, démarrent comme Kubernetes l'attend, et n'embarquent aucune faille grave déjà corrigeable.

**Le problème qu'ils résolvent.**
Un Dockerfile correct peut quand même produire une image dangereuse : compte administrateur, secret copié par erreur, outil de développement embarqué, paquet vulnérable hérité de l'image de base. Ces défauts ne se voient que dans l'image construite.

**Comment ils fonctionnent.**
Le job `build:images` construit les trois images une seule fois, en parallèle, et les dépose dans le registre GitLab sous une étiquette de travail, `ci-<sha>`. Deux jobs les contrôlent ensuite en même temps : `test:image` vérifie leur structure avec container-structure-test, `test:security:images` cherche leurs failles avec Trivy. Si les deux réussissent, `publish:images` les publie. Voir [Publication des images](publication-images.md).

**Définitions**

| Terme | Définition |
|---|---|
| **BuildKit (bake)** | moteur de Docker qui construit plusieurs images en parallèle. |
| **container-structure-test** | outil libre de Google qui contrôle le contenu et la configuration d'une image. |
| **Faille (CVE)** | défaut de sécurité public, repéré par un identifiant du type `CVE-2026-00000`. |
| **Faille corrigeable** | faille pour laquelle l'éditeur a déjà publié un correctif. |
| **Gravité** | niveau de risque d'une faille. Le projet bloque les niveaux HIGH (élevé) et CRITICAL (critique). |
| **Étiquette de travail** | étiquette `ci-<sha>` donnée aux images à la construction. Elle sert aux contrôles ; l'étiquette définitive est ajoutée à la publication. |
| **Image Docker** | modèle figé d'une application, à partir duquel Docker crée des conteneurs. |
| **Trivy** | outil libre qui cherche les failles connues dans les paquets d'une image. |

## Ce qui est vérifié

Les contrôles portent sur les images construites par `build:images`, celles-là mêmes qui seront publiées.

**1. Structure de l'image : 24 contrôles (job `test:image`)**

| Image | Contrôles | Ce qui est vérifié |
|---|---|---|
| **`tests/image/api.yaml`** | 9 | Compte non root, Node 24, application compilée et module commun livré, aucune source ni outil de développement, aucun secret, port 3000. |
| **`tests/image/moderation.yaml`** | 9 | Les mêmes contrôles que l'API, avec le port 3001. |
| **`tests/image/frontend.yaml`** | 6 | Compte non root, configuration nginx valide, site compilé, aucun code source, port 8080. |

Détail des 9 contrôles des images de l'API et de la modération :

- Le compte utilisé n'est pas root (identifiant 1000).
- Node 24 est présent.
- L'application compilée `dist/main.js` existe.
- Le module commun compilé (`@pme/common`) est livré avec l'image.
- Les sources TypeScript sont absentes.
- TypeScript n'est pas installé dans l'image.
- Jest n'est pas installé dans l'image.
- Aucun fichier `.env` n'a été copié.
- Le port, le dossier de travail, la commande de démarrage et `NODE_ENV=production` sont conformes.

Détail des 6 contrôles de l'image de l'interface :

- Le compte utilisé n'est pas root (identifiant 101).
- La configuration de nginx est valide.
- La page `index.html` est présente.
- Le fichier `config.js` est présent. Il est remplacé par le ConfigMap dans le cluster.
- Aucun code source n'est livré.
- Le port 8080 est exposé.

**2. Vulnérabilités : analyse Trivy (job `test:security:images`)**

| Règle | Valeur |
|---|---|
| **Outil** | Image officielle de Trivy, épinglée par son empreinte (`@sha256:…`), la même que pour l'analyse des dépendances. |
| **Gravités bloquantes** | HIGH et CRITICAL |
| **Failles sans correctif** | Ignorées : l'équipe ne peut rien y faire. |
| **Ce qui est analysé** | Les paquets de l'image, pas les secrets ni la configuration. |
| **Exceptions** | Listées dans `.trivyignore`, avec une date d'expiration obligatoire. |
| **Résultat** | Un tableau dans le log et un rapport JSON par image. |

!!! warning "Attention"
    Une exception du fichier `.trivyignore` cesse de s'appliquer à sa date d'expiration. La pipeline échoue alors de
    nouveau, ce qui oblige l'équipe à revoir la décision. Chaque exception doit être justifiée par un commentaire.

## Quand il se lance

- Sur la branche principale, à chaque pipeline, sans lancement manuel.
- `build:images` démarre tout de suite. `test:image` et `test:security:images` attendent la fin de la construction, puis tournent en parallèle.

Ainsi, chaque commit sur la branche principale produit trois images contrôlées et étiquetées avec le même SHA : le registre
ne garde jamais des images plus anciennes que le code. `build:images` est le job le plus long de la pipeline : environ 2 à 3
minutes avec le cache de construction rempli, et plus de 6 minutes lorsqu'il est vide (voir ci-dessous). Sa limite est fixée à
6 minutes.

## Construction et cache

Les trois images sont construites en parallèle par `docker buildx bake`, avec un constructeur BuildKit qui peut lire et
écrire un cache dans le registre GitLab. Elles sont envoyées directement au registre (`--push`) : les deux jobs de
contrôle les y récupèrent, sans reconstruire.

| Élément | Rôle |
|---|---|
| **`docker-bake.hcl`** | Déclare les trois images et, pour chacune, l'emplacement du cache (`cache/api`, `cache/moderation`, `cache/frontend`). |
| **Dépôts `cache/`** | Conservent les couches déjà construites. Ils ne sont pas des images à déployer : ne pas les supprimer. |
| **Images de base épinglées** | Les Dockerfile désignent `node` et `nginx-unprivileged` par leur empreinte (`@sha256:…`). Sans cela, une mise à jour de l'image sur Docker Hub invaliderait tout le cache. |
| **Renouvellement hebdomadaire** | `build:images` donne la semaine en cours (`APK_REFRESH`, par exemple `2026-49`) au Dockerfile de l'interface. Sa couche `apk upgrade` est ainsi reconstruite une fois par semaine : sans cela, le cache la garderait figée et les correctifs du système n'arriveraient jamais. |
| **Étape `prod-deps`** | Dans les Dockerfile de l'API et de la modération, installe uniquement les dépendances de production. Elle ne change que si `package-lock.json` change. |

Une couche n'est reconstruite que si les fichiers qu'elle utilise changent. Tant que `package-lock.json` est identique,
`npm ci` n'est donc pas refait : c'est ce qui fait passer la construction de plusieurs minutes à quelques secondes. Le
premier passage, ou le premier après un changement de dépendances ou d'empreinte d'image de base, remplit le cache : il dépasse alors la limite de 6 minutes et se relance avec `Retry` sur ce seul job. Le cache est
facultatif : s'il est indisponible, la construction se fait quand même, sans lui.

## Publication

Si les deux contrôles réussissent, `publish:images` ajoute l'étiquette définitive aux trois images, dans le registre GitLab.
Voir [Publication des images](publication-images.md).

## Où voir le résultat

- **Log de `build:images`** : la construction des trois images et leur envoi au registre.
- **Log de `test:image`** : le résultat des contrôles de structure, image par image.
- **Log de `test:security:images`** : un tableau des failles par image.
- **Artefacts de `test:security:images`** : les rapports `trivy-api.json`, `trivy-moderation.json` et `trivy-frontend.json`, conservés une semaine.
- **Statut de la pipeline** : `test:image` échoue si un contrôle de structure échoue, `test:security:images` s'il reste une faille grave non justifiée.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`tests/image/api.yaml`** | Décrit les contrôles de l'image de l'API. |
| **`tests/image/moderation.yaml`** | Décrit les contrôles de l'image de la modération. |
| **`tests/image/frontend.yaml`** | Décrit les contrôles de l'image de l'interface. |
| **`docker-bake.hcl`** | Décrit la construction parallèle des trois images et l'emplacement de leur cache dans le registre. |
| **`.trivyignore`** | Liste les failles acceptées temporairement, avec leur expiration. |
| **`api/Dockerfile`** | Fabrique l'image de l'API en trois étapes : dépendances de production, compilation, image finale sans `npm`. Son contexte de construction est la racine du dépôt, car l'image embarque aussi `libs/common`. |
| **`moderation-service/Dockerfile`** | Fabrique l'image de la modération, avec le même contexte et les mêmes étapes. |
| **`frontend/Dockerfile`** | Fabrique l'image de l'interface, à partir de l'image `nginx-unprivileged`, dont les paquets système sont mis à jour à la construction. |
| **`.gitlab-ci.yml`** | Définit les trois jobs : `build:images`, `test:image` et `test:security:images`. |

## Commandes essentielles

À lancer dans un terminal, depuis le dossier du projet, Docker et Minikube démarrés.

**Prérequis de `make image-test`.** Cette commande suppose que container-structure-test et Trivy sont installés sur l'ordinateur. Ce n'est pas obligatoire : les jobs `test:image` et `test:security:images` passent ces contrôles à chaque commit sur la branche principale.

| Commande | Description |
|---|---|
| **`make image`** | Construit les trois images, puis les rend disponibles dans Minikube. |
| **`make image-test`** | Contrôle la structure puis les vulnérabilités des trois images, comme `test:image` et `test:security:images`. |
| **`docker buildx bake`** | Construit les trois images en parallèle, comme la pipeline. |

!!! tip "Astuce"
    Pour retarder une faille sans correctif durable, ajouter son identifiant dans `.trivyignore` avec une date
    d'expiration proche et un commentaire. Ne jamais l'ajouter sans date.

!!! note "À savoir"
    Les versions de container-structure-test (1.19.3) et de Trivy (0.71.2) sont fixées. Trivy est lancé depuis son image
    officielle, désignée par son empreinte : une étiquette Docker peut être réécrite, pas une empreinte. container-structure-test
    reste téléchargé depuis GitHub, vérifié par sa somme de contrôle, avec trois nouvelles tentatives en cas d'échec.

!!! note "À savoir"
    **Les failles viennent aussi des images de base.** Trivy a signalé des failles qui ne venaient pas des dépendances du projet :
    des paquets Alpine de l'image nginx (le frontend), nginx lui-même, et des outils livrés avec l'image Node (`npm`,
    `corepack`, `yarn`). Les corrections sont dans les Dockerfile : mise à jour des paquets système (`apk upgrade`) pour
    l'interface, passage à `nginx-unprivileged` en version 1.30.7, qui corrige des failles de nginx (la commande `apk upgrade` ne
    peut pas les corriger, car nginx est installé depuis les paquets de nginx.org), et suppression de `npm`, `corepack` et `yarn`
    de l'image finale de l'API et de la modération, où ils ne servent pas à lancer l'application.

!!! warning "Attention"
    Le script d'un job tourne dans un seul shell : un bloc qui se termine par `exit` arrête tout le script avec succès. Les
    analyses Trivy ne s'exécutaient alors jamais, alors que le job restait vert. Les blocs utilisent donc
    `test "$status" -eq 0`.

!!! note "À savoir"
    La base de vulnérabilités de Trivy est d'abord téléchargée depuis un miroir d'Amazon, puis depuis GitHub si le miroir est
    indisponible. La limite de débit du site d'origine faisait échouer des analyses.

## Pour aller plus loin

- [Documentation de container-structure-test](https://github.com/GoogleContainerTools/container-structure-test)
- [Documentation de Trivy](https://trivy.dev/latest/docs/)
- [Fiche container-structure-test du projet](../outils/container-structure-test.md)
- [Fiche Trivy du projet](../outils/trivy.md)
