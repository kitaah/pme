# Versions et release

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Calcule automatiquement le numéro de version à partir des messages de commit, puis crée le tag Git, la release GitLab et le fichier `CHANGELOG.md` |
| **Job** | `release`, dernier job de la pipeline : il ne démarre que si tous les autres jobs ont réussi |
| **Outil** | [semantic-release](https://semantic-release.gitbook.io/semantic-release) 25, en open source |
| **Configuration** | `.releaserc.json` (plugins) et le job `release` du fichier `.gitlab-ci.yml` |
| **Déclencheur** | Chaque pipeline sur la branche principale. S'il n'y a rien à publier, le job réussit sans rien créer |
| **Résultat** | Un tag Git `vX.Y.Z`, une release GitLab et une mise à jour de `CHANGELOG.md` |

## Description

Une **version** est un numéro qui désigne un état précis du code, par exemple `0.2.0`. Le projet suit le **versionnement
sémantique** (Semantic Versioning) : un numéro à trois chiffres, `MAJEUR.MINEUR.CORRECTIF`, où chaque chiffre dit la nature
du changement.

| Chiffre | Quand il augmente | Exemple |
|---|---|---|
| **Majeur** | Un changement qui casse la compatibilité : ce qui fonctionnait avant ne fonctionne plus pareil. | `0.2.0` devient `1.0.0` |
| **Mineur** | Une nouvelle fonctionnalité, sans rien casser. | `0.1.0` devient `0.2.0` |
| **Correctif** | Une correction de bug, sans nouvelle fonctionnalité. | `0.1.0` devient `0.1.1` |

**Le problème : une version choisie à la main.**
Décider d'un numéro de version à la main demande de relire tout ce qui a changé depuis la dernière fois. On oublie de le
faire, on se trompe de chiffre, on écrit le journal des changements à la fin, de mémoire. Au bout de quelques semaines,
plus personne ne sait ce qui a été livré dans quelle version.

**Comment semantic-release le résout.**
Il lit les messages de commit écrits au format des **Conventional Commits** (`type(portée): description`), depuis le
dernier tag. Cette convention est une spécification publique, en version 1.0.0. Le type de chaque commit indique la nature du changement : `fix` pour un correctif, `feat` pour une
fonctionnalité. L'outil en déduit le numéro suivant, sans intervention humaine. La version n'est donc plus une décision,
mais le résultat d'une règle.

**Ce qu'il produit.**
À chaque release, trois éléments sont créés ensemble :

- **Un tag Git** (`v0.2.0`) : une étiquette posée sur un commit, qui désigne le code exact de cette version.
- **Une release GitLab** : une page qui regroupe le tag et les notes de version.
- **Le fichier `CHANGELOG.md`** : le journal de toutes les versions, généré, jamais écrit à la main. Il est enregistré dans
  le dépôt par un commit automatique.

**Définitions**

| Terme | Définition |
|---|---|
| **Breaking change** | Changement qui casse la compatibilité avec la version précédente. Il fait passer au numéro majeur suivant. |
| **Changelog** | Journal qui liste, version par version, les nouveautés et les corrections. |
| **Conventional Commits** | Spécification publique (version 1.0.0) d'écriture des messages de commit : `type(portée): description`. |
| **Jeton d'accès personnel** | Mot de passe secondaire d'un compte GitLab, avec des droits précis et une date d'expiration. Il permet à la pipeline d'écrire dans le dépôt au nom de ce compte. |
| **Release** | Publication officielle d'une version, avec ses notes. |
| **Tag** | Étiquette fixe posée sur un commit, par exemple `v0.2.0`. |

## Intérêt

| Bénéfice | Explication |
|---|---|
| **Version objective** | Le numéro découle des commits, pas d'une opinion. Deux personnes arrivent au même résultat. |
| **Journal toujours à jour** | `CHANGELOG.md` est produit à chaque release, avec un lien vers chaque commit. |
| **Traçabilité** | Chaque version est un tag Git : on retrouve le code exact d'une version, et on peut revenir dessus. |
| **Aucune étape manuelle** | Personne n'a à penser à « faire la release » : elle suit la pipeline. |
| **Garde-fou** | Une release n'est créée que si les tests, les analyses et la publication des images ont tous réussi. |

## Comment ça marche

1. Tous les autres jobs de la pipeline réussissent, y compris `publish:images`. Si l'un échoue, `release` ne démarre pas.
2. `release` récupère tout l'historique et tous les tags (`GIT_DEPTH: "0"`) : sans eux, il ne peut pas savoir ce qui a
   changé depuis la dernière version.
3. semantic-release trouve le dernier tag et lit les commits qui le suivent.
4. Il calcule la version suivante d'après les règles ci-dessous. S'il n'y a aucun changement qui compte, il s'arrête là.
5. Sinon, il écrit les notes de version, met à jour `CHANGELOG.md`, crée le commit du journal, pose le tag et crée la
   release GitLab.

Le commit du journal porte le message `chore(release): X.Y.Z [skip ci]`. La mention `[skip ci]` empêche GitLab de lancer une
nouvelle pipeline pour ce commit : sans elle, chaque release en déclencherait une autre.

## Règles de calcul de la version

Le projet suit la [spécification Conventional Commits 1.0.0](https://www.conventionalcommits.org/fr/v1.0.0/). Elle fixe
trois règles de version, et seulement trois. L'outil en ajoute une quatrième.

| Dans les commits depuis le dernier tag | Effet | Origine de la règle |
|---|---|---|
| Un breaking change : un `!` juste avant les deux-points (`refactor(api)!: ...`), ou un pied de message `BREAKING CHANGE:` (ou `BREAKING-CHANGE:`), quel que soit le type | Version **majeure** | Spécification |
| Au moins un `feat` | Version **mineure** | Spécification |
| Au moins un `fix` | **Correctif** | Spécification |
| Au moins un `perf` | **Correctif** | Règle par défaut de semantic-release, absente de la spécification |
| Seulement `docs`, `ci`, `chore`, `refactor`, `test`, `style` ou `build` | **Aucune release** | Spécification : ces types sont permis, mais sans effet sur la version |
| Un message qui ne respecte pas le format | **Ignoré** par le calcul, sans erreur | Spécification : un commit hors format est simplement manqué par les outils |

C'est le changement le plus important qui décide : un `feat` et trois `fix` donnent une version mineure, pas quatre
versions.

La spécification ne définit que `feat` et `fix`. Les autres types (`docs`, `ci`, `chore`...) sont ceux de
`@commitlint/config-conventional`, la liste qu'elle cite en exemple, reprise de la convention d'Angular.

!!! note "À savoir"
    La spécification demande que le type ne dépende pas de la casse : `Fix` vaut `fix`. semantic-release ne le respecte
    pas toujours : un essai avec `Fix(api): ...` ne produit aucune version. Les types s'écrivent donc toujours en
    minuscules, ce que la [convention de commits](convention-commits.md) du projet impose déjà. Seul `BREAKING CHANGE` s'écrit en majuscules.

!!! warning "Attention"
    Un message hors format n'est pas refusé par semantic-release : il est simplement ignoré. Un `fix` mal écrit ne produira
    donc aucune version, sans qu'aucune alerte ne le signale. C'est pourquoi la [convention de commits](convention-commits.md)
    est vérifiée à l'écriture de chaque commit et par la pipeline (job `lint:commits`).

## Les images n'ont pas d'étiquette de version

Les images Docker gardent leur étiquette actuelle, le SHA court du commit, posée par `publish:images`. La release crée le
tag Git, la release GitLab et le journal, et rien d'autre.

- La VM de déploiement construit ses images à partir du code : une étiquette de version n'y servirait à rien.
- Le lien reste traçable : le tag `vX.Y.Z` désigne un commit, et le SHA court de ce commit est l'étiquette de l'image.
- Aucun job supplémentaire ne consomme du quota de minutes.

Si le besoin apparaît, un job lancé sur les tags pourra ajouter l'étiquette de version aux images déjà publiées, avec
`docker buildx imagetools create --tag`, comme le fait `publish:images`.

## Mise en place

Ces étapes se font une seule fois, dans cet ordre. Le jeton et la variable d'abord, le tag ensuite, la configuration en
dernier : chaque étape a besoin de la précédente.

### 1. Créer le jeton d'accès

Le jeton automatique d'un job GitLab (`CI_JOB_TOKEN`) peut lire le dépôt, mais pas y pousser : semantic-release a besoin
d'un jeton à part. En entreprise, on utilise un **jeton d'accès de projet**, limité au seul projet. Sur GitLab.com, il
demande un abonnement Premium ou Ultimate : le projet, sur l'offre gratuite, utilise donc un **jeton d'accès personnel**
de type *Legacy*.

1. Cliquer sur son avatar, en haut à gauche, puis *Edit profile* > *Access tokens*.
2. Cliquer sur *Add new token*, puis choisir **Legacy token**.
3. Remplir le formulaire :

    | Champ | Valeur |
    |---|---|
    | **Token name** | `semantic-release-pme` |
    | **Expiration date** | Courte, par exemple la fin du projet. La noter. |
    | **Scopes** | `api` (créer la release) et `write_repository` (pousser le tag et `CHANGELOG.md`) |

4. Cliquer sur *Create token*, puis **copier le jeton tout de suite** : GitLab ne l'affiche qu'une fois.

!!! warning "Attention"
    Un jeton personnel agit au nom de son propriétaire, sur tous ses projets GitLab, pas seulement celui-ci. C'est
    pourquoi la variable de l'étape suivante est masquée et protégée. Le jeton expire : un jeton expiré fait échouer le
    job `release`, et lui seul. Les commits de release restent signés `semantic-release-bot`.

!!! note "À savoir"
    Les jetons *Fine-grained*, limités à un projet, seraient plus sûrs. Ils sont récents et leur compatibilité avec
    semantic-release n'a pas été vérifiée : le projet en reste au jeton *Legacy*.

### 2. Créer la variable CI/CD

1. Dans le projet : *Settings* > *CI/CD* > *Variables* > *Add variable*.
2. Remplir le formulaire :

    | Champ | Valeur |
    |---|---|
    | **Key** | `GITLAB_TOKEN` (nom attendu par semantic-release) |
    | **Value** | le jeton copié à l'étape 1 |
    | **Visibility** | *Masked* : le jeton n'apparaît jamais dans les logs |
    | **Protect variable** | coché : la variable n'est transmise qu'aux branches protégées |
    | **Expand variable reference** | décoché |

3. Vérifier que `main` est protégée : *Settings* > *Repository* > *Protected branches*. Sans cela, la variable protégée
   n'est pas transmise au job `release`.

### 3. Poser le tag de départ

semantic-release calcule la version à partir du dernier tag. Pour partir de `0.1.0`, la version du `package.json`, le tag
`v0.1.0` doit exister sur la branche principale.

Le tag se pose **avant** de pousser la configuration de semantic-release (étape 4). Sans tag, l'outil lirait tout
l'historique, y trouverait les anciens `feat` et `fix`, et publierait directement une version `1.0.0`.

```bash
git checkout main
git pull
git tag v0.1.0
git push origin v0.1.0
```

Le push d'un tag ne lance pas de pipeline : la pipeline ne démarre que sur une branche. Le tag apparaît dans GitLab, sous
*Code* > *Tags*.

### 4. Pousser la configuration

```bash
git add .releaserc.json
git commit -m "ci(release): add the semantic-release configuration"
git push
```

Ce commit lance une pipeline. Il est de type `ci` : son job `release` vérifie le jeton, les droits et la configuration,
sans rien publier. C'est le premier test. Le log du job doit montrer :

- les plugins `@semantic-release/changelog`, `@semantic-release/git` et `@semantic-release/gitlab` chargés ;
- « Found git tag v0.1.0 », puis « There are no relevant changes, so no new version is released » ;
- aucune erreur `EGITNOPERMISSION` ni `EINVALIDGITLABTOKEN`.

La première vraie version arrive avec le premier commit `fix` ou `feat` qui suit.

!!! tip "Astuce"
    Pour refaire un essai plus tard sans rien publier : *Build* > *Pipelines* > *New pipeline*, branche `main`, variable
    `RELEASE_DRY_RUN` à `true`. Le job `release` calcule la version, vérifie le jeton et les droits, affiche les notes de
    version dans son log, puis s'arrête : aucun tag, aucun commit, aucune release n'est créé.

### En cas d'échec

| Message dans le log du job `release` | Cause et correction |
|---|---|
| Plugins `@semantic-release/npm` et `@semantic-release/github` chargés | `.releaserc.json` est absent du dépôt, souvent enregistré sans son point. Vérifier avec `git ls-files .releaserc.json`, qui doit afficher le nom du fichier. |
| `EGITNOPERMISSION` ou « You are not allowed to push code » | `GITLAB_TOKEN` est absent, expiré, ou non transmis (branche `main` non protégée). Reprendre les étapes 1 et 2. |
| `EINVALIDGITLABTOKEN` | Le jeton n'a pas le droit `api`, ou il a expiré. En créer un nouveau. |

## Règles du job

| Règle | Valeur |
|---|---|
| **Branche concernée** | Branche principale uniquement. |
| **Condition** | Tous les autres jobs ont réussi (c'est le dernier stage, sans dépendance explicite). |
| **Image** | `node:24`, qui contient `git`. Les images Alpine du reste de la pipeline n'en ont pas. |
| **Versions des outils** | Épinglées dans les variables du job. semantic-release 26 demande Node 26 : le projet reste sur la version 25. |
| **Un seul à la fois** | `resource_group: release` : deux pipelines proches ne créent jamais deux releases en même temps. |
| **Jamais interrompu** | Un nouveau commit n'annule pas un job `release` en cours : un tag posé sans journal laisserait un état à moitié fait. |

## Où voir le résultat

- **Log du job `release`** : la version calculée, ou « There are no relevant changes, so no new version is released ».
- **Interface GitLab** : *Code* > *Tags* pour les tags, *Déployer* > *Releases* pour les releases et leurs notes.
- **Fichier `CHANGELOG.md`** à la racine du dépôt, mis à jour par un commit `chore(release): X.Y.Z [skip ci]`.

## Limites connues

- Le champ `version` du `package.json` racine ne change pas : le dépôt n'est pas publié sur npm, et la source de vérité de
  la version est le tag Git.
- Dans les versions `0.x`, un changement qui casse la compatibilité fait passer à `1.0.0` : semantic-release ne traite pas
  `0.x` à part.
- Le job ajoute une minute environ au pipeline et au quota mensuel de 400 minutes.
- Le commit du journal est poussé sur la branche principale par le jeton : si le jeton n'a pas le droit d'y pousser, le job échoue
  avant de créer le tag.

!!! tip "Astuce"
    Pour savoir quelle version produirait un commit avant de le fusionner, regarder son type : `fix` donne un correctif,
    `feat` une version mineure. Le format du message est vérifié à chaque `git commit` : voir la
    [convention de commits](convention-commits.md).

## Pour aller plus loin

- [Documentation de semantic-release](https://semantic-release.gitbook.io/semantic-release)
- [Spécification Conventional Commits 1.0.0](https://www.conventionalcommits.org/fr/v1.0.0/)
- [Versionnement sémantique](https://semver.org/lang/fr/)
- [Publication des images](publication-images.md)
