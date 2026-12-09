# GitLab CI

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Lance automatiquement les contrôles de qualité à chaque modification de la branche principale |
| **Version** | Service GitLab.com, offre gratuite de 400 minutes de calcul par mois sur les runners partagés |
| **Adresse en local** | Aucune : <https://gitlab.com/kitaah/pme> |

## Description

GitLab CI/CD est la fonction d'**intégration continue** de GitLab. Elle lit un fichier placé à la racine du dépôt,
`.gitlab-ci.yml`, qui décrit les contrôles à lancer et les conditions de leur déclenchement.

**Pourquoi automatiser les contrôles ?**
Les tests existent déjà et peuvent être lancés à la main. Le problème n'est pas de les écrire, mais de les lancer
systématiquement : un vendredi soir, sur une correction « évidente », personne ne les lance. GitLab CI les exécute à
chaque modification, sans que personne ait à y penser, et conserve le résultat. Un défaut est ainsi repéré en quelques
minutes plutôt qu'en démonstration.

**Ce qu'est un job.**
Un **job** est une tâche isolée, par exemple « lancer les tests de l'API ». Il s'exécute dans un conteneur neuf, sur
une machine appelée **runner**, fournie par GitLab ou installée par l'équipe. Rien ne subsiste d'un job à l'autre, hormis ce qui est explicitement
conservé : c'est ce qui rend les résultats reproductibles et indépendants de l'ordinateur de chacun.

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

conteneur: "1. Conteneur neuf\nsur un runner" {class: boite}
code: "2. Récupération\ndu code" {class: boite}
script: "3. Exécution\ndu contrôle" {class: boite}
rapports: "4. Rapports\net verdict" {class: boite}

conteneur -> code -> script -> rapports
```

**Les jobs sont indépendants, sauf deux enchaînements.**
Aucun job n'attend les autres, à deux exceptions près : l'analyse de la qualité (`quality:sonar`) a besoin des rapports de
couverture produits par les tests, et les images suivent une chaîne : `build:images` construit, `test:image` et
`test:security:images` contrôlent, `publish:images` publie. La durée d'une pipeline est donc celle de sa chaîne la plus
longue, et non la somme de tous les jobs.

**Tous les contrôles tournent à chaque pipeline.**
Un seul job est manuel (`test:performance:scale`, hors du verdict) et aucun ne dépend des fichiers modifiés : chaque commit sur la
branche principale passe par la chaîne complète. Cela donne un résultat lisible d'un coup d'œil et ne laisse aucune image publiée sans avoir été contrôlée.
La durée reste courte parce que les jobs sont indépendants et que les couches des images sont mises en cache dans le
registre. Le quota de 400 minutes mensuelles se protège en groupant
les modifications en peu de commits, ou en exécutant les jobs sur un [runner auto-hébergé](../pipeline/runner-auto-heberge.md).

**Les outils sont épinglés et vérifiés.**
Trivy et Hadolint sont lancés depuis leur image officielle, désignée par son empreinte (`@sha256:…`). Les deux programmes
encore téléchargés, container-structure-test et k6, le sont dans une version précise, et leur somme de contrôle est
vérifiée avant usage. Une pipeline qui réussit aujourd'hui donnera donc le même résultat dans six mois, et un outil
modifié sur le serveur d'origine serait détecté.

**Définitions**

| Terme | Définition |
|---|---|
| **Artefact** | Fichier produit par un job et conservé, par exemple un rapport de tests. |
| **Cache** | Dossier conservé d'un job à l'autre pour éviter de retélécharger les mêmes dépendances. |
| **Étape (stage)** | Regroupement de jobs. Le projet en utilise huit : tests, qualité, intégration, construction, images, publication, performance, release. |
| **Intégration continue (CI)** | Pratique qui consiste à contrôler automatiquement le code à chaque modification. |
| **Job** | Tâche de la pipeline, par exemple « lancer les tests de l'API ». |
| **Pipeline** | Ensemble des jobs lancés pour une même modification. |
| **Runner** | Machine qui exécute les jobs : un runner partagé fourni par GitLab, ou un runner auto-hébergé installé par l'équipe. |
| **Service** | Conteneur auxiliaire démarré pendant un job, comme PostgreSQL ou NATS. |

## Rôle dans le projet

- Il exécute les vingt-cinq jobs automatiques de la pipeline : tests unitaires, analyse SonarCloud, lint du code (ESLint, complexité,
  typage, Prettier), lint YAML, lint des messages de commit, lint des Dockerfile, recherche de secrets, tests d'intégration, analyse des dépendances, analyse des images
  d'Istio, construction, contrôle (structure et failles) et publication des images, scan dynamique ZAP, tests de performance, création de la version.
- Ses jobs suivent la forme `<famille>:<détail>` : `lint:`, `test:`, `build:`, `publish:` et `quality:`. Le job `release` fait exception : il est seul de sa famille.
- Il ne se déclenche que sur la branche principale, et lance tous les jobs à chaque pipeline, sauf un job manuel : `test:performance:scale` (test de montée en charge sur la VM).
- Il publie les images vérifiées dans le registre de conteneurs du projet.
- Il publie les rapports de tests et de couverture dans l'interface de GitLab.
- Il conserve le résultat de chaque pipeline, ce qui prouve que chaque modification a été contrôlée.
- Sans lui, les contrôles dépendraient de la rigueur de chacun et de la machine utilisée.

Le détail de chaque contrôle est décrit dans la [vue d'ensemble de la pipeline](../pipeline/index.md).

!!! note "À savoir"
    Les valeurs sensibles, comme le jeton d'accès à SonarCloud, sont définies dans les réglages CI/CD du projet, et
    masquées dans les logs. Elles ne sont jamais écrites dans le dépôt.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`.gitlab-ci.yml`** | Décrit les étapes, les jobs, leurs conditions et leurs rapports. |
| **`sonar-project.properties`** | Configure l'analyse de qualité lancée par un job. |
| **`docker-bake.hcl`** | Décrit la construction des trois images. |
| **`.hadolint.yaml`** | Règle le niveau d'échec du contrôle des Dockerfile (`lint:dockerfile`). |
| **`.yamllint.yml`** | Règle le contrôle des fichiers YAML. |
| **`commitlint.config.js`** | Règle le contrôle des messages de commit (`lint:commits`), partagé avec le hook `.husky/commit-msg`. |
| **`.releaserc.json`** | Configure le calcul de la version et la release (`release`). |
| **`<module>/eslint.config.mjs`** | Règle ESLint de chaque module, dont les seuils de complexité. |
| **`.trivyignore`** | Liste les failles acceptées temporairement, avec leur date d'expiration. |
| **`.gitleaks.toml`** | Règle la recherche de secrets (`test:security:secrets`), partagé avec `make secrets-scan`. |
| **`scripts/perf-ci.sh`** | Enchaîne le démarrage de l'API et le test de performance. |
| **`tests/`** | Contient les contrôles d'images et les scénarios de performance. |

## Commandes essentielles

Chaque contrôle de la pipeline a son équivalent sur l'ordinateur, à lancer depuis le dossier du projet.

| Commande | Description |
|---|---|
| **`make test`** | Lance les tests unitaires, comme les jobs `test:unit:*`. |
| **`make coverage`** | Lance les tests avec la couverture et ses seuils. |
| **`make test-integration`** | Lance les tests d'intégration, comme le job `test:integration` (Docker démarré). |
| **`make test-photos`** | Lance seulement les tests du stockage des photos, avec un vrai Garage (Docker démarré). |
| **`make test-perf`** | Lance le test de charge k6, comme le job `test:performance` (Docker et k6 requis). |
| **`make lint`** | Lance ESLint et le contrôle des types, comme le job `lint:code`. |
| **`make format-check`** | Vérifie la mise en forme, comme le job `lint:code`. |
| **`make lint-yaml`** | Contrôle les fichiers YAML, comme le job `lint:yaml`. |
| **`make lint-docker`** | Contrôle les Dockerfile, comme le job `lint:dockerfile`. |
| **`git commit`** | Vérifie le message, comme le job `lint:commits`, grâce au hook installé par `npm install`. |
| **`make image-test`** | Contrôle les images, comme les jobs `test:image` et `test:security:images`. Demande container-structure-test et Trivy installés sur l'ordinateur. |
| **`make istio-scan`** | Analyse les images d'Istio, comme le job `test:security:istio`. |
| **`make quality`** | Enchaîne les contrôles statiques. |

!!! note "À savoir"
    Dans GitLab, le menu **Build**, puis **Pipelines**, liste les pipelines et leur résultat. Le menu **Build**, puis
    **Jobs**, donne accès au log complet de chaque job, qui indique la cause exacte d'un échec.

!!! warning "Attention"
    Chaque pipeline consomme le quota gratuit de 400 minutes de calcul par mois. Une fois épuisé, plus aucun job ne
    démarre avant le mois suivant : mieux vaut regrouper les corrections mineures en un seul envoi, ou utiliser un runner
    auto-hébergé, qui n'est pas décompté.

!!! tip "Astuce"
    Lancer le contrôle équivalent sur son ordinateur avant de pousser évite un aller-retour de plusieurs minutes et
    économise le quota mensuel.

## Pour aller plus loin

- [Vue d'ensemble de la pipeline du projet](../pipeline/index.md)
- [Runner GitLab auto-hébergé](../pipeline/runner-auto-heberge.md)
- [Documentation de GitLab CI/CD](https://docs.gitlab.com/ci/)
- [Référence du fichier `.gitlab-ci.yml`](https://docs.gitlab.com/ci/yaml/)
