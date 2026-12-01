# Convention de commits

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Impose un format commun à tous les messages de commit, pour que l'historique soit lisible et que la version du projet se calcule automatiquement |
| **Convention** | [Conventional Commits 1.0.0](https://www.conventionalcommits.org/fr/v1.0.0/) : `type(portée): description` |
| **Outils** | commitlint 21.3.0 (vérification), husky 9.1.7 (hook Git sur l'ordinateur) |
| **Vérification** | Deux fois : à chaque `git commit` sur l'ordinateur, puis par le job `lint:commits` dans la pipeline |
| **Configuration** | `commitlint.config.js` à la racine du dépôt |

## Description

Un **message de commit** est la phrase qui accompagne chaque modification enregistrée dans Git. Il dit ce qui a changé et
pourquoi. Le projet impose à ces messages un format précis, défini par une spécification publique : les
**Conventional Commits**.

```text
type(portée): description
```

- Le **type** dit la nature du changement : `feat` pour une fonctionnalité, `fix` pour une correction, `docs` pour la
  documentation…
- La **portée**, facultative, dit quelle partie du projet est touchée : `api`, `frontend`, `k8s`…
- La **description** résume le changement en une ligne.

**Le problème : un historique illisible et une version impossible à calculer.**
Sans règle, chacun écrit ses messages à sa façon : « correction », « wip », « maj ». Au bout de quelques semaines,
l'historique ne permet plus de savoir ce qui a été livré, ni quand. Surtout, le calcul automatique de la version
(semantic-release, voir [Versions et release](versions-et-release.md)) lit le type de chaque commit : un message hors
format est simplement ignoré, sans erreur ni alerte. Une correction mal décrite ne produirait aucune version.

**Comment le projet l'impose.**
Le format est vérifié deux fois, par le même outil et les mêmes règles :

1. **Sur l'ordinateur, à chaque `git commit`.** Un **hook Git** (un script que Git lance de lui-même à un moment précis)
   appelle commitlint. Si le message ne respecte pas le format, le commit est refusé, avec le motif : on corrige le message
   tout de suite, avant que le commit n'existe.
2. **Dans la pipeline, par le job `lint:commits`.** Le hook dépend de l'ordinateur de chacun : il peut être absent, ou
   contourné avec `git commit --no-verify`, et un commit fait dans l'interface de GitLab ne passe pas par lui. La pipeline
   refait donc la vérification sur tous les commits de chaque envoi.

**Définitions**

| Terme | Définition |
|---|---|
| **Breaking change** | Changement qui casse la compatibilité avec la version précédente. Il se signale par un `!` avant les deux-points, ou par une ligne `BREAKING CHANGE:` en fin de message. |
| **commitlint** | Outil open source qui vérifie qu'un message de commit respecte des règles. |
| **Conventional Commits** | Spécification publique (version 1.0.0) d'écriture des messages de commit. |
| **Hook Git** | Script que Git lance de lui-même à un moment précis, par exemple juste avant d'enregistrer un commit. |
| **husky** | Outil open source qui installe les hooks Git du projet sur l'ordinateur de chaque développeur. |
| **Portée** | Partie du projet touchée par un commit, entre parenthèses après le type. |
| **Type** | Nature d'un changement : fonctionnalité, correction, documentation… |

## Ce qui est vérifié

### Les types

La spécification ne définit que `feat` et `fix`. Les autres types sont ceux de `@commitlint/config-conventional`, la liste
qu'elle cite en exemple, reprise de la convention d'Angular.

| Type | Quand l'utiliser | Effet sur la version |
|---|---|---|
| **`feat`** | Une nouvelle fonctionnalité | Version mineure (`0.1.0` → `0.2.0`) |
| **`fix`** | Une correction de bug | Correctif (`0.1.0` → `0.1.1`) |
| **`perf`** | Une amélioration des performances | Correctif |
| **`refactor`** | Une réécriture du code sans changement de comportement | Aucune |
| **`test`** | Un ajout ou une modification de tests | Aucune |
| **`docs`** | La documentation seulement | Aucune |
| **`ci`** | La pipeline | Aucune |
| **`build`** | La construction : Dockerfile, dépendances de build | Aucune |
| **`chore`** | La maintenance courante, sans effet sur le code livré | Aucune |
| **`style`** | La mise en forme du code, sans changement de sens | Aucune |
| **`revert`** | L'annulation d'un commit précédent | Aucune |

Quel que soit le type, un breaking change (`feat(api)!: ...`) donne une version majeure.

### Les portées

La portée est facultative : un commit qui touche tout le dépôt peut s'en passer (`chore: met à jour les outils`). Quand
elle est donnée, elle doit appartenir à cette liste fermée (règle `scope-enum`) :

| Portée | Partie du projet |
|---|---|
| **`api`** | Le service API (NestJS) |
| **`moderation`** | Le service de modération |
| **`frontend`** | L'interface React |
| **`common`** | Le module commun `libs/common` |
| **`k8s`** | Les manifestes Kubernetes et les outils du cluster (ingress, Istio, observabilité) |
| **`ci`** | La pipeline GitLab CI |
| **`docs`** | La documentation MkDocs et le README |
| **`ansible`** | Le déploiement sur la VM |
| **`deps`** | Les mises à jour de dépendances |
| **`release`** | Les commits créés par semantic-release |

### Les autres règles

| Règle | Exemple refusé |
|---|---|
| **Type obligatoire, en minuscules** | `Fix(api): ...`, `correction du cache` |
| **Description obligatoire** | `fix(api):` |
| **Description sans majuscule initiale ni point final** | `fix(api): Corrige le cache.` |
| **En-tête de 100 caractères au plus** | une première ligne trop longue |

Une ligne vide doit séparer l'en-tête du corps du message : son absence est signalée en avertissement, sans refus. Les
commits de fusion (`Merge branch ...`) et d'annulation produits par Git ne sont pas vérifiés.

### Exemples

| Message | Résultat |
|---|---|
| `fix(api): corrige l'expiration du cache des annonces` | Accepté, correctif |
| `feat(frontend): ajoute le filtre par catégorie` | Accepté, version mineure |
| `docs: met à jour le guide de démarrage` | Accepté, sans portée |
| `feat(api)!: renomme le champ price en amount` | Accepté, version majeure |
| `docs(pipeline): documente la release` | Refusé : `pipeline` n'est pas une portée de la liste |
| `Fix(api): corrige le cache` | Refusé : type en majuscule |
| `correction du cache` | Refusé : ni type, ni format |

## Mise en place sur l'ordinateur

Le hook s'installe tout seul avec les dépendances du projet : le script `prepare` du `package.json` racine lance husky à
chaque `npm install` ou `npm ci`. Une seule commande suffit, après avoir récupéré le dépôt :

```bash
npm install        # ou make install
```

Pour vérifier que le hook est actif :

```bash
git config core.hooksPath     # doit afficher .husky/_
```

!!! note "À savoir"
    Le script `prepare` s'écrit `husky || true`. Les Dockerfile de l'API et de la modération installent les dépendances à
    la racine sans les outils de développement (`npm ci --omit=dev`) : husky y est absent, et sans `|| true` la
    construction des images échouerait. Dans la pipeline, la variable `HUSKY: "0"` empêche l'installation du hook,
    inutile sur un runner.

## Quand il se lance

| Où | Quand | Ce qui est vérifié |
|---|---|---|
| **Ordinateur** | À chaque `git commit` | Le message du commit en cours |
| **Pipeline** | À chaque envoi sur la branche principale | Tous les commits de l'envoi (de `CI_COMMIT_BEFORE_SHA` au commit de la pipeline) |
| **Pipeline lancée à la main** | *Build* > *Pipelines* > *New pipeline* | Le dernier commit seulement |

Le job `lint:commits` est indépendant des autres. Il utilise l'image `node:24`, qui contient `git`, et n'installe que
commitlint, pas tout le projet : il dure quelques secondes.

## Où voir le résultat

- **Sur l'ordinateur** : le commit est refusé et le terminal affiche chaque règle non respectée, précédée de `✖`.
- **Logs du job `lint:commits`** : chaque message vérifié, puis les écarts trouvés.
- **Statut de la pipeline** : le job échoue dès qu'un message est hors format.

## Corriger un écart

**Sur l'ordinateur**, le commit n'a pas été créé : relancer `git commit` avec un message corrigé.

**Dans la pipeline**, le commit existe déjà et il a été envoyé. Sur la branche principale, réécrire l'historique d'une
branche partagée est à éviter : le message reste tel quel, et le job reste rouge pour cette pipeline. Le commit suivant,
bien écrit, la fait repasser au vert. Si le commit fautif devait produire une version (un `fix` ou un `feat` mal écrit),
la refaire avec un commit vide correctement nommé :

```bash
git commit --allow-empty -m "fix(api): corrige l'expiration du cache des annonces"
git push
```

!!! warning "Attention"
    `git commit --no-verify` contourne le hook. La pipeline vérifie quand même le message : ce raccourci ne fait que
    reporter l'erreur.

!!! tip "Astuce"
    Pour vérifier un message avant de commiter, sans rien créer :
    `echo "fix(api): corrige le cache" | npx commitlint`.

## Pour aller plus loin

- [Spécification Conventional Commits 1.0.0](https://www.conventionalcommits.org/fr/v1.0.0/)
- [Documentation de commitlint](https://commitlint.js.org/)
- [Documentation de husky](https://typicode.github.io/husky/)
- [Versions et release](versions-et-release.md)
