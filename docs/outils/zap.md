# OWASP ZAP

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Cherche les failles de l'application **en marche**, en l'observant comme le ferait un visiteur |
| **Version** | Image officielle `ghcr.io/zaproxy/zaproxy:stable`, désignée par son empreinte (`@sha256:…`) dans la pipeline |
| **Adresse en local** | Aucune : outil lancé dans un conteneur, sans interface à ouvrir |
| **Réglages** | Les options du job `test:dast`, dans `.gitlab-ci.yml` |

## Description

OWASP ZAP (Zed Attack Proxy) est un outil open source de test de sécurité dynamique. Il explore une application qui
tourne, enregistre les réponses qu'elle renvoie, puis les compare à une liste de règles de sécurité.

**Le problème qu'il résout.**
L'analyse du code, des dépendances et des images ne dit pas ce que l'application envoie vraiment au navigateur. Un
en-tête de sécurité oublié dans la configuration du serveur, un cookie sans protection ou un message d'erreur trop
bavard n'apparaissent qu'une fois l'application lancée. ZAP les voit, parce qu'il regarde les réponses réelles.

**Comment il fonctionne.**
ZAP suit les liens de l'application pendant un temps limité : c'est l'exploration. Il analyse ensuite chaque réponse
avec une soixantaine de règles. Le scan « baseline » utilisé par le projet est **passif** : ZAP observe sans rien
envoyer de malveillant. Chaque règle donne un résultat : réussi, avertissement ou échec. ZAP produit ensuite un rapport
HTML lisible et un rapport JSON.

**Ce qui mérite d'être souligné.**
Un scan passif sans identifiant ne voit que la surface publique. Les routes protégées de l'API répondent par un refus,
que ZAP ne peut pas explorer plus loin. Pour aller au fond de l'API, il faut un scan authentifié, fondé sur sa
description OpenAPI, puis un scan **actif**, qui envoie de vraies attaques et se réserve à un environnement jetable.

**Définitions**

| Terme | Définition |
|---|---|
| **Baseline** | scan passif et rapide de ZAP, conçu pour tourner dans une pipeline. |
| **DAST** | test de sécurité dynamique (Dynamic Application Security Testing) : l'application est testée pendant qu'elle tourne. |
| **Exploration** | parcours automatique des liens de l'application pour découvrir ses pages. |
| **Scan actif** | scan qui envoie de vraies attaques (injections, XSS) pour vérifier qu'elles échouent. |
| **Scan passif** | scan qui observe les réponses sans rien modifier ni attaquer. |

## Rôle dans le projet

- Il tourne à chaque pipeline dans le job `test:dast`, sur l'API et l'interface construites pour le commit, lancées
  avec PostgreSQL et NATS comme services du job (voir [Tests dynamiques de sécurité](../pipeline/tests-dynamiques.md)).
- Il vérifie les en-têtes de sécurité (politique de contenu, protection contre le clickjacking, `X-Content-Type-Options`,
  HSTS), les cookies et les fuites d'information.
- Il est non bloquant : ses alertes sont à trier avant qu'il puisse faire échouer la pipeline.
- Il complète les analyses du code ([SonarCloud](sonarcloud.md)), des secrets ([gitleaks](gitleaks.md)) et des
  images ([Trivy](trivy.md)), sans les remplacer.
- Les scans authentifié et actif sont prévus sur un environnement de recette, avec Keycloak.

!!! note "À savoir"
    ZAP exige un dossier de travail `/zap/wrk` pour écrire ses rapports. Un job GitLab ne le crée pas : le job le crée
    lui-même avant de lancer le scan, puis copie les rapports dans `zap-reports/`.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`.gitlab-ci.yml`** | Le job `test:dast`, ses services et les options du scan. |
| **`zap-reports/`** | Rapports HTML et JSON du dernier scan, conservés une semaine comme artefacts de la pipeline. |

## Commandes essentielles

| Commande | Description |
|---|---|
| **`zap-baseline.py -t <adresse> -I -m 1`**<br>**`-r rapport.html -J rapport.json`** | Lance un scan baseline d'une minute sur l'adresse donnée, sans échouer sur un simple avertissement. |
| **`zap-baseline.py -t <adresse> -g regles.tsv`** | Génère un fichier de règles, toutes en avertissement, à adapter ensuite. |

!!! warning "Attention"
    Un scan actif ne se lance jamais sur la production, ni sur une application dont on n'est pas responsable : il
    envoie de vraies attaques et peut modifier des données.

!!! tip "Astuce"
    Le rapport HTML (`zap-reports/zap-frontend.html`) est le plus rapide à lire : chaque alerte y figure avec son
    niveau, les adresses concernées et la correction conseillée.

## Pour aller plus loin

- [Site officiel d'OWASP ZAP](https://www.zaproxy.org/)
- [Documentation du scan baseline](https://www.zaproxy.org/docs/docker/baseline-scan/)
- [Tests dynamiques de sécurité dans la pipeline](../pipeline/tests-dynamiques.md)
