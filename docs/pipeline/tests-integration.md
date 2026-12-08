# Tests d'intégration

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Vérifie que les briques fonctionnent ensemble, avec une vraie base PostgreSQL, un vrai broker NATS et un vrai stockage Garage |
| **Job** | `test:integration` |
| **Outils** | Jest et Testcontainers, sur un service Docker-in-Docker |
| **Déclencheur** | Chaque pipeline, sur la branche principale |
| **Nombre de tests** | 41 : 31 pour l'API et 10 pour le service de modération, dont 16 qui vérifient les critères d'acceptation |

## Description

Les tests d'intégration vérifient que les briques fonctionnent ensemble, avec une vraie base PostgreSQL, un vrai broker NATS et un vrai stockage Garage. Les tests unitaires utilisent des doublures. Ces tests-ci prouvent que les vrais composants s'entendent.

**Le problème qu'ils résolvent.**
Un test unitaire remplace la base et le broker par des doublures : il ne peut pas voir un désaccord entre le code et les vrais composants, comme une contrainte de la base ou le comportement réel du flux NATS.

**Comment ils fonctionnent.**
Testcontainers démarre un vrai PostgreSQL, un vrai NATS et un vrai Garage dans des conteneurs jetables, fournis par un Docker-in-Docker propre au job. Un faux Keycloak signe les jetons de test. Les tests de l'API l'appellent par HTTP avec [Supertest](../outils/supertest.md), comme le ferait le navigateur. Les conteneurs sont supprimés à la fin.

**Ils prouvent aussi la fonctionnalité métier.**
Chaque critère d'acceptation du dépôt d'annonce a son test, nommé d'après lui (par exemple « CA-01.2 refuse une annonce sans jeton (401) et n'enregistre rien »). Le rapport de tests de la pipeline montre ainsi le résultat de chaque critère, sans job supplémentaire.

**Définitions**

| Terme | Définition |
|---|---|
| **Critère d'acceptation** | condition qu'une user story doit remplir pour être acceptée, écrite au format « Étant donné, Quand, Alors ». |
| **Déduplication** | refus par NATS d'un message déjà reçu récemment. |
| **Docker-in-Docker** | service qui fournit un Docker au job de la pipeline, détruit à la fin du job. |
| **Faux Keycloak** | petit serveur local qui signe des jetons de test. L'API vérifie leur signature pour de vrai. |
| **Test d'appel** | test qui envoie une vraie requête HTTP à l'API et vérifie sa réponse. |
| **Test d'intégration** | test qui fait travailler plusieurs composants réels ensemble. |
| **Testcontainers** | bibliothèque qui démarre des conteneurs Docker jetables pendant les tests, puis les supprime. |

## Ce qui est vérifié

La pipeline lance **41 tests d'intégration** dans un seul job : 31 pour l'API et 10 pour le service de modération.

| Élément réel | Version | Rôle dans les tests |
|---|---|---|
| **PostgreSQL** | 18 (image Alpine) | Stocke les annonces et la file de modération. |
| **NATS avec JetStream** | 2.14 (image Alpine) | Transmet les événements entre l'API et la modération. |
| **Garage** | 1.1.0 (image du cluster) | Stocke les photos des annonces, comme dans le POC (stockage objet compatible S3). |
| **Faux Keycloak** | Serveur local | Signe les jetons, ce qui évite de démarrer le vrai Keycloak. |

### API (31 tests)

| Fichier | Tests | Ce qui est vérifié |
|---|---|---|
| **`api/test/integration/`**<br>**`listings.integration-spec.ts`** | 24 | Authentification, dépôt d'annonce, catégories, lieux de remise, validation, fichier refusé, lecture des annonces, sondes de santé. |
| **`api/test/integration/`**<br>**`listings-broker.integration-spec.ts`** | 3 | Publication dans le vrai flux NATS, rejeu ignoré, erreur 503 si NATS tombe |
| **`api/test/integration/`**<br>**`photo-storage.integration-spec.ts`** | 4 | Photo enregistrée dans le vrai Garage (WebP, réduite à 1 600 px), URL signée qui la relit à l'identique, suppression effective, fichier refusé sans rien écrire |

Dans le premier fichier, NATS est remplacé par une doublure pour tester l'API seule. Le second fichier utilise le vrai NATS. Le troisième teste le service de photos seul contre un vrai Garage : le dépôt, le bucket et la clé sont créés au démarrage, comme le fait `make garage-init`.

Ces tests envoient le dépôt en JSON, sans photo, sauf un : il envoie en multipart un fichier qui n'est pas une image.
Le stockage des photos y est configuré mais injoignable, car le fichier est refusé au décodage, avant tout appel au
stockage. Le ré-encodage d'une vraie image et son enregistrement dans [Garage](../outils/garage.md) sont couverts par
les [tests unitaires](tests-unitaires.md).

Détail des 24 tests du premier fichier :

- Une requête sans jeton est refusée (401), sans rien enregistrer ni publier.
- Un jeton d'un autre émetteur est refusé (401).
- Un jeton d'un autre client est refusé (401).
- Un jeton expiré est refusé (401).
- Un utilisateur sans le rôle membre est refusé (403), sans rien enregistrer ni publier.
- Un dépôt valide est enregistré en attente de validation, et l'événement est publié (201).
- Une annonce est rangée dans la catégorie choisie (clé étrangère vérifiée en base) ; sans catégorie elle prend « Autres », et un code inconnu est refusé (400) sans rien enregistrer.
- Une annonce est rangée dans le lieu de remise choisi, renvoyé avec son libellé ; un lieu inconnu est refusé (400), et sans lieu l'annonce prend « à convenir ».
- `GET /api/v1/categories` renvoie les huit catégories de départ dans l'ordre d'affichage, et `GET /api/v1/handover-places` les cinq lieux ; chacune est refusée sans jeton (401).
- Six annonces invalides sont refusées (400), sans rien enregistrer : titre absent, titre vide, titre trop court, description trop longue, état inconnu, champ inattendu.
- Un fichier qui n'est pas une image est refusé (415), avec un message explicite au format RFC 9457 et sans détail technique, sans rien enregistrer.
- Si NATS est injoignable, l'annonce est retirée et l'API répond 503.
- Un membre ne voit que ses propres annonces, avec leur statut.
- Les sondes de santé répondent sans jeton.

### Service de modération (10 tests)

| Fichier | Tests | Ce qui est vérifié |
|---|---|---|
| **`moderation-service/test/integration/`**<br>**`moderation.integration-spec.ts`** | 6 | Consommation de l'événement, rejeu sans doublon, message mal formé, accès à la file selon le rôle. |
| **`moderation-service/test/integration/`**<br>**`moderation-broker.integration-spec.ts`** | 4 | Messages conservés pendant un arrêt, flux des messages en échec, consommateur durable. |

Ce que ces tests prouvent d'important :

- Un message déposé pendant l'arrêt du service de modération est traité au redémarrage. Aucune annonce n'est perdue.
- Un message déjà traité est acquitté sans créer de doublon.
- Un message mal formé part dans un flux à part et n'est pas enregistré.
- La file de modération refuse un membre (403) et une requête sans jeton (401). Elle répond (200) à un modérateur.

## Critères d'acceptation vérifiés

Le dépôt d'annonce compte 9 critères d'acceptation, vérifiés par 16 tests. Chaque test commence par l'identifiant de son
critère : on le retrouve dans l'onglet « Tests » de la pipeline.

| Critère | Ce qui est attendu | Tests | Fichier |
|---|---|---|---|
| **CA-01.1** | Une annonce valide est enregistrée en attente de modération (201). | 1 | `listings.integration-spec.ts` |
| **CA-01.2** | Sans jeton, la demande est refusée (401) et rien n'est enregistré. | 1 | `listings.integration-spec.ts` |
| **CA-01.3** | Sans le rôle membre, la demande est refusée (403) et rien n'est enregistré. | 1 | `listings.integration-spec.ts` |
| **CA-01.4** | Une annonce invalide est refusée (400), un fichier qui n'est pas une image aussi (415), avec un message explicite. | 7 | `listings.integration-spec.ts` |
| **CA-01.5** | L'événement « annonce soumise » est publié sur le bus, au format attendu par la modération. | 1 | `listings-broker.integration-spec.ts` |
| **CA-02.1** | Un membre ne voit que ses propres annonces, avec leur statut. | 1 | `listings.integration-spec.ts` |
| **CA-03.1** | L'annonce entre dans la file de modération, une seule fois même si l'événement arrive deux fois. | 2 | `moderation.integration-spec.ts` |
| **CA-03.2** | Si la modération est arrêtée, l'événement est conservé et traité à son redémarrage. | 1 | `moderation-broker.integration-spec.ts` |
| **CA-03.3** | Si NATS est injoignable, le dépôt est refusé (503) et rien n'est enregistré. | 1 | `listings-broker.integration-spec.ts` |

Les tests de l'API (CA-01 et CA-02, CA-03.3) l'appellent par HTTP. Ceux de la modération (CA-03.1 et CA-03.2) lui
transmettent l'événement, dont un par le vrai NATS. Les autres tests d'intégration gardent un nom qui décrit leur
comportement : ils vérifient la sécurité technique, les données de référence ou le fonctionnement interne, pas un
critère du backlog.

## Quand il se lance

- Sur la branche principale, à chaque pipeline.

## Où voir le résultat

- **Onglet « Tests » de la pipeline** : les rapports JUnit des deux modules y sont réunis.
- **Log du job** : il montre chaque module à la suite. Les deux sont testés même si le premier échoue.
- **Artefacts du job** : les fichiers `junit-integration.xml` sont conservés une semaine.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`api/test/integration/`** | Contient les tests d'intégration de l'API. |
| **`moderation-service/test/integration/`** | Contient les tests d'intégration de la modération. |
| **`api/test/support/infrastructure.ts`** | Démarre PostgreSQL, NATS et Garage dans des conteneurs jetables. |
| **`api/test/support/jwt-helper.ts`** | Fournit le faux Keycloak et ses jetons de test. |
| **`moderation-service/test/support/`** | Les mêmes fichiers d'appui pour la modération. |
| **`api/test/support/jest-setup.ts`** | Fixe un délai large pour le téléchargement des images. |
| **`api/jest.config.js`** | Déclare le projet « integration » de Jest (même fichier pour la modération). |
| **`.gitlab-ci.yml`** | Définit le job `test:integration` et son service Docker. |

## Commandes essentielles

À lancer dans un terminal, depuis le dossier du projet, Docker démarré.

| Commande | Description |
|---|---|
| **`make test-integration`** | Lance les tests d'intégration de l'API et de la modération. |
| **`make test-photos`** | Lance seulement les 4 tests du stockage des photos, avec un vrai Garage. |
| **`cd api && npm run test:integration`** | Lance seulement ceux de l'API. |

!!! note "À savoir"
    Dans la pipeline, un seul job exécute les deux modules. Le démarrage de Docker-in-Docker, environ 40 secondes, n'est
    ainsi payé qu'une fois.

!!! note "À savoir"
    Les images de PostgreSQL, de NATS et de Garage sont téléchargées par le miroir de Google. C'est plus rapide et sans limite de
    débit.

!!! tip "Astuce"
    Un nouveau test qui vérifie un critère d'acceptation commence par l'identifiant du critère, par exemple
    `CA-02.1 ...`. Un test qui ne vérifie pas de critère garde un nom qui décrit son comportement.

!!! warning "Attention"
    NATS retient les messages déjà reçus pendant 2 minutes. Chaque test utilise donc un identifiant d'annonce unique,
    sans quoi un rejeu serait ignoré par erreur.

!!! tip "Astuce"
    Pour un seul module, `cd api && npm run test:integration` évite de démarrer les conteneurs de la modération. Docker
    doit être démarré dans tous les cas.

## Pour aller plus loin

- [Documentation de Testcontainers](https://node.testcontainers.org/)
- [Documentation de Supertest](https://github.com/ladjs/supertest)
- [Docker-in-Docker avec GitLab CI](https://docs.gitlab.com/ci/docker/using_docker_build/)
