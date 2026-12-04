# Tests dynamiques de sécurité (ZAP)

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Cherche les failles de l'application **en marche** : en-têtes HTTP manquants, cookies mal protégés, fuites d'information, failles d'injection |
| **Outil** | OWASP ZAP (image officielle `ghcr.io/zaproxy/zaproxy`) |
| **Statut** | **Prévu dans la pipeline cible, non implémenté dans le dépôt de démonstration** |
| **Où** | Environnement de recette, une fois l'application déployée avec Keycloak |
| **Déclencheur** | Après chaque déploiement sur la recette (baseline et API), puis chaque trimestre (scan actif complet) |
| **Responsable** | Référent sécurité |

## Description

Les autres contrôles de la pipeline lisent du code, des dépendances ou des images : aucun ne regarde l'application quand
elle répond à des requêtes. Un **test dynamique** (DAST) comble ce manque. ZAP joue le rôle d'un visiteur qui explore
l'application, puis analyse ce qu'elle renvoie.

**Pourquoi pas dans la pipeline de démonstration.**
Un scan utile a besoin de l'application complète, avec Keycloak et le routage de Traefik. La pipeline de démonstration
ne déploie pas de recette : elle construit et contrôle les images. Un essai de scan sur ces seules images, sans
Keycloak, ne voyait que les pages publiques et les refus 401. Il a été écarté plutôt que de présenter un contrôle peu
parlant.

**Définitions**

| Terme | Définition |
|---|---|
| **DAST** | Test de sécurité dynamique : l'application est lancée, puis attaquée ou observée de l'extérieur. |
| **Scan passif** | ZAP observe les réponses sans rien casser : en-têtes, cookies, messages d'erreur. |
| **Scan actif** | ZAP envoie de vraies attaques (injections, XSS). À réserver à un environnement jetable. |
| **Recette** | Environnement de test qui ressemble à la production, mais sans données réelles. |

## Les trois niveaux

| Niveau | Ce que fait ZAP | Cible | Quand |
|---|---|---|---|
| **1. Baseline** | Scan passif de l'interface et de l'API publiques | Recette | Après chaque déploiement |
| **2. API authentifiée** | Parcourt l'API à partir de sa spécification OpenAPI, avec un jeton Keycloak d'un compte de test | Recette | Après chaque déploiement, au plus tard avant une release majeure |
| **3. Scan actif complet** | Envoie des attaques réelles sur toutes les routes | Recette, base jetable | Chaque trimestre, par une tâche planifiée |

Les niveaux 1 et 2 sont une étape de la pipeline cible, placée après le déploiement sur la recette et avant la release.
Le niveau 3 est trop long et trop bruyant pour tourner à chaque commit : il est planifié.

## Règles de décision

- **Fichier de règles** (`.zap/rules.tsv`) : il indique, pour chaque alerte, si elle ignore, avertit ou fait échouer le scan.
- **Échec** attendu pour un en-tête de sécurité absent (CSP, `X-Content-Type-Options`, protection contre le clickjacking), une version de serveur affichée ou un cookie sans attribut `Secure`.
- **Exception** : une alerte ignorée est notée avec sa raison et sa date de revue, comme les exceptions de failles de [Trivy](analyse-dependances.md).
- **Mise en place progressive** : le premier scan est non bloquant, le temps de trier les alertes. Il devient bloquant ensuite.

## Ce qui n'est pas prévu

- Aucun scan actif sur la production.
- Aucun scan sur la pipeline de démonstration.
- Les rapports ZAP ne remplacent pas un test d'intrusion réalisé par un tiers.

!!! note "À savoir"
    Cette page décrit la cible. Le dépôt ne contient pas encore de job ZAP, de fichier `.zap/rules.tsv` ni de commande
    `make dast`. Ils seront ajoutés avec l'environnement de recette. Voir aussi [Sécurité de l'application](../securite/application.md).
