# Publication des images Docker

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Dépose les trois images de l'application dans le registre privé de GitLab, uniquement après tous les contrôles |
| **Job** | `publish:images`, qui attend `test:image` et `test:security:images` |
| **Signature** | `sign:images`, qui attend `publish:images` : signature de chaque image publiée avec Cosign, sans clé, puis vérification |
| **Registre** | `registry.gitlab.com/kitaah/pme` |
| **Étiquette** | SHA court du commit, sans étiquette `latest` |
| **Déclencheur** | Chaque pipeline sur la branche principale, si les deux contrôles des images réussissent |

## Description

La publication met à disposition les trois images de l'application dans un registre privé, uniquement après qu'elles ont réussi tous les contrôles. Une image publiée est donc une image vérifiée.

**Le problème qu'elle résout.**
Sans publication, les images contrôlées disparaissent à la fin du job, et ce qui serait déployé plus tard serait une reconstruction qui pourrait différer de ce qui a été vérifié. La publication garde l'image exacte qui a passé les contrôles.

**Comment elle fonctionne.**
La publication est un job à part, `publish:images`, qui ne démarre que si `test:image` et `test:security:images` ont réussi. Si un contrôle échoue, rien n'est publié. Sinon, les trois images déjà construites reçoivent l'étiquette définitive, le SHA court du commit, directement dans le registre. Le détail est donné dans la rubrique « Comment ça marche ».

**Définitions**

| Terme | Définition |
|---|---|
| **Dépôt d'images** | ensemble des versions d'une même image dans le registre. |
| **Étiquette (tag)** | nom de version d'une image, par exemple `a1b2c3d4`. |
| **Étiquette de travail** | étiquette `ci-<sha>` donnée à la construction, avant les contrôles. Elle ne prouve pas qu'une image est contrôlée. |
| **Étiquette immuable** | étiquette qui désigne toujours la même image et n'est jamais réécrite. |
| **Registre de conteneurs** | entrepôt où l'on dépose et d'où l'on télécharge les images Docker. GitLab en fournit un par projet. |
| **SHA court** | les 8 premiers caractères de l'identifiant d'un commit. |
| **Empreinte (digest)** | identifiant unique d'une image, calculé à partir de son contenu (`sha256:…`). Contrairement à une étiquette, elle ne peut pas être réaffectée à une autre image. |
| **Signature** | preuve cryptographique, rangée dans le registre à côté de l'image, qu'elle a été produite par une pipeline précise. |
| **Signature sans clé (keyless)** | signature faite avec un certificat de quelques minutes, obtenu en prouvant l'identité de la pipeline. Aucune clé privée n'est stockée ni à protéger. |

## Intérêt

| Bénéfice | Explication |
|---|---|
| **Traçabilité** | Chaque image est liée à un commit précis. On sait quel code tourne dans quelle image. |
| **Image vérifiée** | L'image déployée est celle qui a passé les 24 contrôles et l'analyse Trivy, pas une reconstruction qui pourrait différer. |
| **Retour arrière** | En cas de problème, on redéploie l'étiquette précédente sans rien reconstruire. |
| **Livraison continue** | La pipeline ne s'arrête plus à « tester » : elle fournit un résultat prêt à déployer. |
| **Preuve** | Les exigences de déployabilité et de sécurité des images sont démontrées sur des images qui existent encore après la pipeline. |
| **Simplicité** | Le registre est fourni avec le projet GitLab. Il n'y a ni service à installer ni secret à gérer. |

## Ce qui est publié

| Image | Adresse dans le registre |
|---|---|
| **API** | `registry.gitlab.com/kitaah/pme/api:<sha>` |
| **Modération** | `registry.gitlab.com/kitaah/pme/moderation:<sha>` |
| **Interface** | `registry.gitlab.com/kitaah/pme/frontend:<sha>` |

`<sha>` est le SHA court du commit qui a produit l'image.

Les mêmes images portent aussi, dans les mêmes dépôts, l'étiquette de travail `ci-<sha>`, posée à la construction. Seule
l'étiquette `<sha>` garantit une image contrôlée : une image qui n'a que l'étiquette `ci-<sha>` a été construite, mais n'a pas
réussi tous les contrôles.

## Comment ça marche

`publish:images` est la **dernière étape** de la chaîne des images : `build:images`, puis `test:image` (24 contrôles de
structure) et `test:security:images` (analyse Trivy), puis la publication.

1. `build:images` construit les trois images et les dépose dans le registre avec l'étiquette de travail `ci-<sha>`.
2. `test:image` et `test:security:images` les contrôlent. Si l'un des deux échoue, `publish:images` ne démarre pas : rien n'est publié.
3. Sinon, et seulement sur la branche principale, `publish:images` ajoute l'étiquette `<sha>` aux trois images, avec `docker buildx imagetools create`.

Cette commande ajoute l'étiquette directement dans le registre : rien n'est téléchargé, aucun Docker-in-Docker n'est
nécessaire, et l'image publiée porte la même empreinte que l'image contrôlée. Elles ne sont donc pas reconstruites.

## Signature des images

Une fois les images publiées, le job `sign:images` signe chacune avec **Cosign** (projet Sigstore), puis vérifie la signature. Une image signée prouve qu'elle vient bien de la pipeline de la branche principale de ce projet, et qu'elle n'a pas été remplacée depuis.

1. GitLab remet au job un jeton d'identité (`id_tokens`, audience `sigstore`).
2. Sigstore l'échange contre un certificat valable quelques minutes, qui contient l'identité de la pipeline.
3. Le job lit l'empreinte de chaque image dans le registre et signe cette empreinte, jamais l'étiquette.
4. La signature est rangée dans le registre, à côté de l'image, et inscrite dans un journal public de transparence (Rekor).
5. Le job vérifie ensuite chaque signature, en exigeant l'identité attendue : le fichier `.gitlab-ci.yml` de ce projet, sur la branche principale.

Cosign est installé dans le job à une version précise (`v3.1.3`), et son binaire est vérifié par sa somme de contrôle SHA-256. Aucun secret n'est à créer.

Pour vérifier une image à la main, avec Cosign installé :

```bash
cosign verify \
  --certificate-identity "https://gitlab.com/kitaah/pme//.gitlab-ci.yml@refs/heads/main" \
  --certificate-oidc-issuer "https://gitlab.com" \
  registry.gitlab.com/kitaah/pme/api:<sha>
```

## Règles de publication

| Règle | Valeur |
|---|---|
| **Branche concernée** | Branche principale uniquement. |
| **Condition** | `test:image` et `test:security:images` ont réussi. |
| **Étiquette** | SHA court du commit. Pas d'étiquette `latest`. |
| **Identifiants** | Fournis par GitLab pour la durée du job. Aucun secret à créer. |
| **Envoi** | Aucun transfert : l'étiquette est ajoutée dans le registre, pour les trois images l'une après l'autre. |
| **Signature** | `sign:images` signe les trois images publiées et vérifie chaque signature. Si une vérification échoue, le job échoue. |

!!! note "À savoir"
    **Pourquoi pas `latest` ?** `latest` change à chaque envoi : on ne sait plus quelle version tourne. Une étiquette liée au commit permet de
    retrouver le code exact d'une image et de revenir en arrière.

## Quand elle a lieu

`publish:images` se lance à chaque pipeline sur la branche principale, une fois les deux contrôles des images réussis.

Chaque commit sur cette branche, y compris un commit de documentation, produit donc trois images portant son SHA, à condition que tous les contrôles réussissent. Si un contrôle échoue, rien n'est publié et la dernière version publiée reste valable.

## Où voir le résultat

- **Log du job `publish:images`** : une commande `imagetools create` par image.
- **Log du job `sign:images`** : l'empreinte de chaque image, puis « signature vérifiée » pour les trois.
- **Interface GitLab** : *Déployer* puis *Registre de conteneurs*, avec les étiquettes et leur date. Le registre contient six dépôts : `api`, `moderation` et `frontend` (les images, avec les étiquettes `<sha>` et `ci-<sha>`), et `cache/api`, `cache/moderation` et `cache/frontend` (le cache de construction, à conserver).

## Récupérer une image

Le registre est privé. Un jeton avec le droit `read_registry` est nécessaire.

```bash
docker login registry.gitlab.com
docker pull registry.gitlab.com/kitaah/pme/api:<sha>
```

## Limites connues

- La signature ne bloque rien à elle seule : rien n'empêche aujourd'hui de déployer une image non signée. Refuser les images non signées demande un contrôleur d'admission dans le cluster (Kyverno, prévu dans la cible, absent de la démonstration).
- La signature sans clé utilise les services publics de Sigstore, qui ne sont pas hébergés en Europe. C'est un choix de démarrage, à revoir si l'hébergement européen est exigé : clé conservée dans un coffre européen, ou Sigstore hébergé par l'entreprise.
- Les images s'accumulent, y compris celles qui n'ont que l'étiquette de travail `ci-<sha>` (contrôles échoués) : une règle de nettoyage du registre doit être activée dans GitLab
  (*Paramètres* > *Paquets et registres* > *Règles de nettoyage*).
- Le déploiement dans Minikube construit encore ses images en local. Il ne télécharge pas celles du registre.
- Le job `build:images` doit rester sous sa limite de 6 minutes, envoi des images au registre compris.

!!! warning "Attention"
    Le registre contient aussi les dépôts `cache/api`, `cache/moderation` et `cache/frontend` : ce sont le cache de
    construction, pas des images à déployer. Les supprimer, par une règle de nettoyage par exemple, vide le cache : le job
    `build:images` dépasse alors sa limite de 6 minutes.

!!! tip "Astuce"
    Pour retrouver l'image d'un commit, copier le SHA court de ce commit (ses 8 premiers caractères) dans la liste des
    commits de GitLab, puis le coller après les deux-points de l'adresse de l'image.

## Pour aller plus loin

- [Registre de conteneurs GitLab](https://docs.gitlab.com/user/packages/container_registry/)
- [Règles de nettoyage du registre](https://docs.gitlab.com/user/packages/container_registry/reduce_container_registry_storage/)
- [Signature sans clé avec Sigstore (GitLab)](https://docs.gitlab.com/ci/yaml/signing_examples/)
- [Tests des images Docker](tests-images.md)
