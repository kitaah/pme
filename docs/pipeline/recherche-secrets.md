# Recherche de secrets

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Repère les secrets oubliés dans le code versionné : clés d'accès, jetons, mots de passe |
| **Job** | `test:security:secrets` |
| **Outil** | [gitleaks](../outils/gitleaks.md) 8.30.0, lancé depuis son image officielle |
| **Déclencheur** | Chaque pipeline, sur la branche principale |

## Description

La recherche de secrets parcourt les fichiers du commit à la recherche de valeurs qui ressemblent à une clé d'accès, un
jeton ou un mot de passe écrit en clair.

**Le problème qu'il résout.**
Un mot de passe collé dans un fichier pour un essai, puis oublié, part dans le dépôt au prochain commit. Une fois
poussé, il est lisible par toute personne qui a accès au dépôt, et il reste dans l'historique de Git même si un commit
suivant le retire. Le projet range ses vrais secrets dans un fichier `.env` jamais versionné, puis les chiffre avec
[Sealed Secrets](../securite/secrets.md) : ce contrôle vérifie qu'aucun n'a échappé à ce circuit.

**Comment il fonctionne.**
gitleaks lit chaque fichier du commit et le compare à ses règles : des formes connues (jetons GitLab ou GitHub, clés
AWS, clés privées…) et une règle générique qui repère une valeur à l'allure aléatoire placée après un mot comme
`password`, `secret` ou `token`. Chaque ressemblance est un écart, et le premier écart fait échouer le job. La valeur
trouvée est masquée dans le journal et dans le rapport : le contrôle ne diffuse pas le secret qu'il vient de trouver.

**Définitions**

| Terme | Définition |
|---|---|
| **Entropie** | mesure du caractère aléatoire d'une chaîne. Une clé générée a une entropie élevée, un mot courant une entropie faible. |
| **Exception** | fichier ou motif que gitleaks ignore, déclaré dans `.gitleaks.toml` avec sa justification. |
| **Faux positif** | valeur signalée à tort : elle ressemble à un secret, mais n'en est pas un. |
| **Masquage (redact)** | remplacement de la valeur trouvée par `REDACTED` dans le journal et le rapport. |
| **Secret** | donnée qui donne un accès : mot de passe, jeton, clé d'API, clé privée. |

## Pourquoi en plus de SonarCloud

| Contrôle | Ce qu'il voit | Ce qu'il ne voit pas |
|---|---|---|
| **Recherche de secrets (gitleaks)** | Tous les fichiers du dépôt : code, YAML, scripts, configuration. Un écart bloque la pipeline. | Un secret ajouté puis retiré dans le même envoi : seul le dernier état des fichiers est lu. |
| **[Analyse SonarCloud](analyse-sonarcloud.md)** | Les secrets dans le code analysé, signalés parmi les autres problèmes de sécurité. | Les fichiers hors de son périmètre d'analyse, comme les manifestes et les scripts. |

## Ce qui est vérifié

| Règle | Valeur |
|---|---|
| **Ce qui est analysé** | Tous les fichiers du commit de la pipeline. Les fichiers non versionnés (`.env`, rapports, dossiers de construction) n'existent pas dans le job. |
| **Règles** | Les règles par défaut de gitleaks, complétées par le fichier `.gitleaks.toml`, partagé avec la commande locale `make secrets-scan`. |
| **Blocage** | Le premier secret trouvé fait échouer le job. |
| **Exceptions** | Le modèle `.env.example` et le realm de Keycloak (valeurs de démonstration), les fichiers `k8s/*-sealed.yaml` (chiffrés, publiables par conception), et les lignes qui lisent une variable d'environnement, comme `env.S3_SECRET_KEY`. |
| **Version de l'outil** | gitleaks 8.30.0, image officielle épinglée par son empreinte (`@sha256:…`) dans la pipeline. |

!!! note "À savoir"
    L'historique complet du dépôt (193 commits) a été vérifié avec les mêmes règles avant la mise en place du job :
    aucun secret n'y figure. Le job vérifie ensuite chaque nouveau commit.

## Quand il se lance

- Sur la branche principale, à chaque pipeline, sans lancement manuel.
- En parallèle des autres jobs de l'étape `test` : il n'attend rien et dure une vingtaine de secondes.

## Où voir le résultat

- **Log du job** `test:security:secrets` : pour chaque écart, le fichier, la ligne, la règle et la valeur masquée.
- **Rapport** `gitleaks-report.json` : le même contenu, en artefact du job pendant une semaine.
- **Statut de la pipeline** : le job échoue dès qu'un secret est trouvé.

## Corriger un écart

1. Lire dans le log le fichier, la ligne et la règle.
2. S'il s'agit d'un vrai secret : le retirer du fichier, le ranger dans `.env`, puis le sceller avec `make seal`.
   **Le changer** ensuite, car il a été exposé.
3. S'il s'agit d'un faux positif : ajouter une exception ciblée dans `.gitleaks.toml`, avec un commentaire qui la justifie.
4. Vérifier sur son ordinateur avec `make secrets-scan`, puis pousser la correction.

!!! warning "Attention"
    Un secret poussé dans le dépôt, même retiré au commit suivant, doit être considéré comme compromis : il reste dans
    l'historique et a pu être copié. Le seul correctif est de le changer.

!!! tip "Astuce"
    Avec gitleaks installé, `make secrets-scan` donne le même verdict que la pipeline en quelques secondes, avant l'envoi
    du code.

## Pour aller plus loin

- [Fiche gitleaks du projet](../outils/gitleaks.md)
- [Gestion des secrets du projet](../securite/secrets.md)
- [Dépôt officiel de gitleaks](https://github.com/gitleaks/gitleaks)
