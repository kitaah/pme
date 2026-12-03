# gitleaks

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Cherche les secrets oubliés dans le code : clés d'accès, jetons, mots de passe |
| **Version** | 8.30.0 dans la pipeline |
| **Adresse en local** | Aucune : outil en ligne de commande |
| **Réglages** | Le fichier `.gitleaks.toml`, à la racine du dépôt |

## Description

gitleaks est un outil open source qui parcourt des fichiers, ou l'historique d'un dépôt Git, à la recherche de secrets
écrits en clair.

**Le problème qu'il résout.**
Un secret qui entre dans un dépôt Git n'en sort plus vraiment : même supprimé, il reste dans l'historique, et toute
personne qui a cloné le dépôt l'a récupéré. Une relecture humaine ne repère pas une clé de quarante caractères au
milieu d'un fichier de configuration. gitleaks fait cette relecture à chaque fois, sans fatigue.

**Comment il fonctionne.**
gitleaks applique une liste de règles. Certaines reconnaissent une forme précise, comme un jeton GitLab (`glpat-…`)
ou une clé privée. Une règle générique repère une valeur à l'allure aléatoire placée après un mot comme `password`,
`secret` ou `token`. Chaque ressemblance est signalée avec le fichier, la ligne et la règle. L'option `--redact`
masque la valeur trouvée, pour que le rapport ne devienne pas lui-même une fuite.

**Ce qui mérite d'être souligné.**
La règle générique produit des faux positifs : un secret chiffré, ou une ligne qui lit une variable d'environnement,
ressemble à un secret. Le projet les écarte un par un dans `.gitleaks.toml`, avec leur justification, plutôt que de
désactiver la règle.

**Définitions**

| Terme | Définition |
|---|---|
| **Allowlist** | liste des fichiers et motifs que gitleaks ignore, déclarée dans `.gitleaks.toml`. |
| **Faux positif** | valeur signalée à tort : elle ressemble à un secret, mais n'en est pas un. |
| **Règle** | motif reconnu par gitleaks, identifié par un nom comme `generic-api-key` ou `gitlab-pat`. |
| **Secret** | donnée qui donne un accès : mot de passe, jeton, clé d'API, clé privée. |

## Rôle dans le projet

- Il tourne à chaque pipeline dans le job `test:security:secrets`, qui échoue au premier secret trouvé
  (voir [Recherche de secrets](../pipeline/recherche-secrets.md)).
- Il se lance aussi sur l'ordinateur avec `make secrets-scan`, avec les mêmes règles, avant l'envoi du code.
- Il garantit que les vrais secrets restent dans `.env`, jamais versionné, puis chiffrés par
  [Sealed Secrets](sealed-secrets.md).
- Les exceptions du projet : le modèle `.env.example` et le realm de Keycloak (valeurs de démonstration), les fichiers
  `k8s/*-sealed.yaml` (chiffrés, publiables par conception), et les lignes qui lisent une variable d'environnement.

!!! note "À savoir"
    Dans la pipeline, gitleaks ne voit que les fichiers versionnés. Sur l'ordinateur, `make secrets-scan` lit tout le
    dossier : il signale donc aussi `.env` et les rapports générés, qui ne partent pas dans le dépôt.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`.gitleaks.toml`** | Règles par défaut de gitleaks et exceptions du projet, chacune justifiée. |
| **`.gitlab-ci.yml`** | Le job `test:security:secrets`. |
| **`Makefile`** | La cible `secrets-scan`. |

## Commandes essentielles

| Commande | Description |
|---|---|
| **`make secrets-scan`** | Cherche des secrets dans tout le dossier du projet. |
| **`gitleaks git .`**<br>**`-c .gitleaks.toml --redact`** | Cherche des secrets dans tout l'historique Git du dépôt. |

!!! warning "Attention"
    Un secret signalé ne se corrige pas en ajoutant une exception. L'exception est réservée aux faux positifs ; un vrai
    secret se retire, se range dans `.env`, et se change, car il a été exposé.

!!! tip "Astuce"
    Lancer `make secrets-scan` avant chaque envoi évite une pipeline en échec, et surtout un secret à changer.

## Pour aller plus loin

- [Dépôt officiel de gitleaks](https://github.com/gitleaks/gitleaks)
- [Recherche de secrets dans la pipeline](../pipeline/recherche-secrets.md)
- [Gestion des secrets du projet](../securite/secrets.md)
