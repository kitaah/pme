# Tests dynamiques de sécurité (ZAP)

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Cherche les failles de l'application **en marche** : en-têtes HTTP manquants, cookies mal protégés, fuites d'information |
| **Outil** | [OWASP ZAP](../outils/zap.md), scan « baseline » (image officielle `ghcr.io/zaproxy/zaproxy`) |
| **Job** | `test:dast` (niveau 1, dans la pipeline) |
| **Déclencheur** | Chaque pipeline, sur la branche principale, une fois les images construites |
| **Blocage** | Non : le job est en `allow_failure`, les alertes sont à trier avant de pouvoir faire échouer la pipeline |
| **Durée** | Environ une minute et demie |
| **Prévu, non implémenté** | Scan de l'API authentifiée et scan actif complet, sur un environnement de recette |

## Description

Les autres contrôles de la pipeline lisent du code, des dépendances ou des images : aucun ne regarde l'application quand
elle répond à des requêtes. Un **test dynamique** (DAST) comble ce manque. ZAP joue le rôle d'un visiteur qui explore
l'application, puis analyse ce qu'elle renvoie.

**Définitions**

| Terme | Définition |
|---|---|
| **DAST** | Test de sécurité dynamique : l'application est lancée, puis observée ou attaquée de l'extérieur. |
| **Scan passif** | ZAP observe les réponses sans rien casser : en-têtes, cookies, messages d'erreur. |
| **Scan actif** | ZAP envoie de vraies attaques (injections, XSS). À réserver à un environnement jetable. |
| **Recette** | Environnement de test qui ressemble à la production, mais sans données réelles. |

## Ce que fait le job `test:dast`

1. Il démarre, comme services du job, PostgreSQL, NATS et les images **API** et **interface** construites pour ce commit.
2. Il attend que l'API réponde à sa sonde de disponibilité (60 secondes au plus).
3. Il lance ZAP deux fois, en scan passif d'une minute : sur `http://api:3000/api`, puis sur `http://frontend:8080`.
4. Il conserve les rapports HTML et JSON dans les artefacts `zap-reports/`, une semaine.

Un réseau Docker par job (`FF_NETWORK_PER_BUILD`) permet aux services de se joindre par leur nom. Sans lui, l'API ne
retrouve pas `postgres`. Les valeurs de connexion sont jetables : les services disparaissent avec le job.

## Premier résultat

| Cible | Règles réussies | Échecs | Avertissements |
|---|---|---|---|
| **Interface** (8 URL explorées) | 65 | 0 | 3, mineurs : contenu pouvant être mis en cache, en-tête `Cross-Origin-Embedder-Policy` absent, mention informative « Modern Web Application » |
| **API** (5 URL explorées) | 65 | 0 | 3, sur des pages 404 : cache et deux en-têtes absents |

L'interface présente les en-têtes de sécurité attendus (politique de contenu, protection contre le clickjacking,
`X-Content-Type-Options`, HSTS).

## Limites du niveau actuel

- **L'API est peu explorée.** Sans Keycloak, ZAP ne voit que des pages 404 : il ne parcourt aucune vraie route. Ce scan ne valide donc pas l'API.
- **Aucune règle personnalisée.** Toute alerte reste un avertissement : le fichier `.zap/rules.tsv` qui fixera ce qui fait échouer le scan n'existe pas encore.
- **Scan passif seulement.** Aucune attaque n'est envoyée.

## Les trois niveaux

| Niveau | Ce que fait ZAP | Cible | Quand | État |
|---|---|---|---|---|
| **1. Baseline** | Scan passif de l'interface et de l'API publiques | Images construites, sans Keycloak | Chaque pipeline | **Implémenté** (`test:dast`) |
| **2. API authentifiée** | Parcourt l'API à partir de sa spécification OpenAPI, avec un jeton Keycloak d'un compte de test | Recette | Après chaque déploiement | Prévu |
| **3. Scan actif complet** | Envoie des attaques réelles sur toutes les routes | Recette, base jetable | Chaque trimestre, tâche planifiée | Prévu |

Les niveaux 2 et 3 ont besoin d'un environnement de recette déployé avec Keycloak, que la pipeline de démonstration ne
crée pas. Le scan actif est trop long et trop bruyant pour tourner à chaque commit.

## Règles de décision prévues

- **Fichier de règles** (`.zap/rules.tsv`) : il indiquera, pour chaque alerte, si elle ignore, avertit ou fait échouer le scan.
- **Échec** attendu pour un en-tête de sécurité absent (CSP, `X-Content-Type-Options`, protection contre le clickjacking), une version de serveur affichée ou un cookie sans attribut `Secure`.
- **Exception** : une alerte ignorée est notée avec sa raison et sa date de revue, comme les exceptions de failles de [Trivy](analyse-dependances.md).
- **Passage en bloquant** : une fois les alertes triées, le job rejoindra les `needs` de `publish:images`.

## Ce qui n'est pas prévu

- Aucun scan actif sur la production.
- Les rapports ZAP ne remplacent pas un test d'intrusion réalisé par un tiers.

!!! note "À savoir"
    L'image ZAP est épinglée par son condensat (`@sha256:…`), comme les autres images d'outils : une nouvelle version de
    ZAP n'entre dans la pipeline que si on met le condensat à jour. Voir aussi [Sécurité de l'application](../securite/application.md).
