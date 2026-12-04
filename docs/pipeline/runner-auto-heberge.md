# Runner GitLab auto-hébergé

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Exécute les jobs de la pipeline sur un ordinateur de l'équipe, à la place des runners partagés de GitLab, afin de ne plus consommer le quota de 400 minutes de calcul par mois |
| **Outil** | [GitLab Runner](https://docs.gitlab.com/runner/) 19.6, en open source |
| **Executor** | Docker : un conteneur neuf par job, en mode privilégié pour que le job puisse lancer Docker-in-Docker |
| **Enregistrement** | Runner de projet sur `kitaah/pme`, qui accepte les jobs sans tag, nommé d'après l'ordinateur (ici `laptop`) |
| **Réglages retenus** | 4 jobs en parallèle, 6 Go de mémoire par job, 8 Go par service Docker-in-Docker |
| **Durée mesurée** | Environ 7 minutes pour une pipeline complète, contre 2 à 3 minutes sur les runners partagés |
| **Adresse en local** | Aucune : le runner interroge GitLab, il n'ouvre aucun port |

## Description

Un **runner** est le programme qui exécute les jobs d'une pipeline. Par défaut, ce sont les runners **partagés** de GitLab :
des machines mises à disposition de tous les projets, dont le temps d'utilisation est compté en minutes. Un runner
**auto-hébergé** fait le même travail, mais sur une machine que l'on contrôle : GitLab continue d'organiser la pipeline
(déclenchement, file d'attente, affichage des résultats), seule l'exécution des jobs change de machine.

**Le problème : un quota vite épuisé.**
L'offre gratuite de GitLab accorde 400 minutes de calcul par mois. Ce quota ne compte pas la durée affichée de la
pipeline, mais la **somme des durées de tous ses jobs** : comme les jobs tournent en parallèle, une pipeline de 3 minutes
peut en consommer une quinzaine. Quelques jours de travail avec des corrections successives suffisent à épuiser le
quota. Une fois épuisé, plus aucun job ne démarre jusqu'au renouvellement mensuel.

**La solution : exécuter les jobs sur sa propre machine.**
Le temps de calcul d'un runner auto-hébergé n'est pas décompté. Pendant le développement, le projet utilise donc un
runner installé sur un ordinateur de l'équipe, qui exécute exactement la même pipeline, sans modification des jobs. Pour la
démonstration, la pipeline repasse sur les runners partagés de GitLab (voir la dernière section).

**Comment il fonctionne.**

- Le service `gitlab-runner` tourne en arrière-plan sur l'ordinateur et **interroge GitLab** à intervalles réguliers :
  « y a-t-il un job pour moi ? ». GitLab ne se connecte jamais à l'ordinateur, ce qui évite d'ouvrir un port.
- Quand un job est disponible, le runner démarre un **conteneur Docker neuf** à partir de l'image indiquée dans
  `.gitlab-ci.yml` (par exemple `node:24-alpine`), y exécute les commandes, puis supprime le conteneur.
- Les logs et les rapports sont renvoyés à GitLab au fur et à mesure : ils s'affichent comme avec un runner partagé.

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

gitlab: "GitLab.com\nfile d'attente des jobs" {class: boite}
runner: "Service gitlab-runner\nsur l'ordinateur" {class: boite}
conteneur: "Conteneur Docker\nneuf par job" {class: boite}
resultat: "Logs et rapports\naffichés dans GitLab" {class: boite}

gitlab -> runner: "1. le runner\ndemande un job"
runner -> conteneur: "2. lance\nle job"
conteneur -> resultat: "3. renvoie\nle résultat"
```

**Les réglages retenus, et pourquoi.**
Le runner est installé sur un ordinateur de travail, qui fait tourner d'autres outils (Minikube, l'éditeur). Sans
limites, quatre jobs lancés en même temps peuvent saturer la mémoire et geler l'ordinateur. Les réglages ci-dessous
protègent la machine : un job trop gourmand est arrêté seul, au lieu de faire tomber tout le système.

| Réglage | Valeur | Raison |
|---|---|---|
| **`concurrent`** | 4 | Les jobs de la pipeline sont indépendants : en lancer quatre à la fois évite une file d'attente (avec 2, la pipeline durait environ 7 minutes de plus). |
| **`request_concurrency`** | 4 | Permet au runner de récupérer plusieurs jobs d'un coup quand la pipeline démarre. |
| **`privileged`** | `true` | Obligatoire pour Docker-in-Docker, utilisé par la construction des images et les tests d'intégration. |
| **`memory`, `memory_swap`** | 6 Go | Plafond de mémoire de chaque job, sans mémoire d'échange supplémentaire. |
| **`service_memory`, `service_memory_swap`** | 8 Go | Plafond du service Docker-in-Docker qui accompagne certains jobs. |
| **`dns`** | `1.1.1.1`, `8.8.8.8` | DNS publics (Cloudflare, Google) pour les conteneurs des jobs : le DNS de la box ne résolvait pas `release-assets.githubusercontent.com` depuis les jobs, d'où l'échec de `test:image`. Les jobs ne voient que des noms de domaine publics, et les téléchargements restent vérifiés par HTTPS et par leur empreinte SHA-256. |
| **`pull_policy`** | `if-not-present` | Une image déjà téléchargée n'est pas retéléchargée : seule la première pipeline est lente. |
| **`--maxWorkers=4`** (dans `.gitlab-ci.yml`) | 4 | Jest et Vitest lancent par défaut presque autant de processus que de cœurs (une vingtaine ici), ce qui dépasse le plafond de 6 Go. |

**Pourquoi la pipeline est plus lente qu'avec les runners partagés.**
La durée d'une pipeline est celle de sa chaîne la plus longue : construction des images, contrôles, publication,
signature, puis release. Cette chaîne représente environ 5 minutes 30 sur l'ordinateur. Elle est surtout limitée par le
réseau : les images et les signatures passent par la connexion internet de l'ordinateur, alors que les runners partagés
sont dans le même réseau que le registre GitLab. Les tests unitaires, les lint et SonarCloud ne durent que quelques
secondes.

**Définitions**

| Terme | Définition |
|---|---|
| **Concurrent** | Nombre maximal de jobs que le runner exécute en même temps. |
| **Docker-in-Docker** | Docker lancé dans un conteneur de job, pour construire des images ou lancer des conteneurs de test. Il demande le mode privilégié. |
| **Executor** | Méthode utilisée par le runner pour exécuter un job. Ici, Docker : un conteneur neuf par job. |
| **Jeton d'authentification** | Code secret commençant par `glrt-`, remis par GitLab à la création du runner. Il prouve au runner qu'il appartient bien au projet. |
| **Mode privilégié** | Droit accordé à un conteneur d'agir presque comme l'ordinateur lui-même. Nécessaire pour Docker-in-Docker, à réserver à des projets de confiance. |
| **OOM (Out Of Memory)** | Situation où la mémoire est épuisée : le système arrête alors des processus pour se protéger. |
| **Quota** | Nombre de minutes de calcul accordé chaque mois sur les runners partagés de GitLab. |
| **Runner de projet** | Runner rattaché à un seul projet. Les autres projets ne peuvent pas l'utiliser. |
| **Runner partagé** | Runner fourni par GitLab, utilisable par tous les projets et décompté du quota. GitLab les appelle « instance runners ». |
| **Tag** | Étiquette qui réserve un job à certains runners. La pipeline n'en utilise aucune : le runner doit donc accepter les jobs sans tag. |

## Rôle dans le projet

- Pendant le développement, il exécute toute la pipeline sur l'ordinateur de l'équipe, sans modifier un seul job.
- Il supprime la dépendance au quota de 400 minutes : on peut relancer une pipeline autant de fois que nécessaire.
- Il se désactive en quelques clics pour revenir aux runners partagés, par exemple pour la démonstration.
- Sans lui, une fois le quota épuisé, plus aucune pipeline ne tourne avant le mois suivant.

!!! note "À savoir"
    Les pipelines exécutées par le runner auto-hébergé s'affichent dans GitLab exactement comme les autres. Au début
    du log de chaque job, la ligne `Running on ... via laptop` indique quel runner l'a exécuté.

## Mise en place

La mise en place se fait une seule fois, sur l'ordinateur qui hébergera le runner. Les commandes ne dépendent pas du
dossier courant : elles se lancent depuis n'importe où.

1. **Vérifier que Docker fonctionne.** Le runner en a besoin pour lancer les jobs.

    ```bash
    docker --version
    sudo systemctl status docker
    ```

    Le service doit être `active (running)`. Quitter l'affichage avec `q`.

2. **Installer GitLab Runner.**

    Sous Linux Mint, relever d'abord le nom de code Ubuntu de la distribution :

    ```bash
    grep UBUNTU_CODENAME /etc/os-release
    ```

    Il vaut `noble` pour Linux Mint 22 et `jammy` pour Linux Mint 21. Puis, en remplaçant `noble` si besoin :

    ```bash
    curl -L "https://packages.gitlab.com/install/repositories/runner/gitlab-runner/script.deb.sh" | sudo os=ubuntu dist=noble bash
    sudo apt install gitlab-runner
    gitlab-runner --version
    ```

    Sous Arch Linux :

    ```bash
    sudo pacman -S gitlab-runner
    sudo systemctl enable --now gitlab-runner
    gitlab-runner --version
    ```

3. **Créer le runner dans GitLab.** C'est GitLab qui fournit le jeton d'authentification.

    1. Ouvrir le projet `kitaah/pme`, puis **Settings**, **CI/CD**, **Runners**.
    2. Cliquer sur **New project runner** (ou **Create project runner**).
    3. Cocher **Run untagged jobs**, car la pipeline n'utilise aucun tag. Laisser le reste vide.
    4. Cliquer sur **Create runner**, puis copier le jeton `glrt-...` affiché. Il ne s'affiche qu'une seule fois.

4. **Enregistrer le runner sur l'ordinateur.** Remplacer `glrt-VOTRE_JETON` par le jeton copié.

    ```bash
    sudo gitlab-runner register --non-interactive \
      --url https://gitlab.com \
      --token glrt-VOTRE_JETON \
      --executor docker \
      --docker-image node:24-alpine \
      --docker-privileged \
      --docker-pull-policy if-not-present
    ```

    La commande crée le fichier `/etc/gitlab-runner/config.toml`. Le jeton y est enregistré : la page de GitLab ne le
    montrera plus.

5. **Régler la parallélité et la mémoire.** Ouvrir le fichier de configuration :

    ```bash
    sudo nano /etc/gitlab-runner/config.toml
    ```

    Passer `concurrent` à `4` (première ligne du fichier), puis compléter les blocs `[[runners]]` et
    `[runners.docker]` comme ci-dessous. Les `...` représentent les valeurs déjà écrites par la commande
    d'enregistrement, à ne pas modifier.

    ```toml
    concurrent = 4

    [[runners]]
      name = "laptop"
      url = "https://gitlab.com"
      token = "..."
      executor = "docker"
      request_concurrency = 4
      [runners.docker]
        tls_verify = false
        image = "node:24-alpine"
        privileged = true
        disable_entrypoint_overwrite = false
        oom_kill_disable = false
        disable_cache = false
        volumes = ["/cache"]
        volume_keep = false
        pull_policy = ["if-not-present"]
        dns = ["1.1.1.1", "8.8.8.8"]
        shm_size = 0
        network_mtu = 0
        memory = "6g"
        memory_swap = "6g"
        service_memory = "8g"
        service_memory_swap = "8g"
    ```

    Enregistrer avec `Ctrl+O` puis `Entrée`, quitter avec `Ctrl+X`. Le runner relit ce fichier tout seul : il n'y a pas
    besoin de le redémarrer.

6. **Démarrer le service et vérifier.**

    ```bash
    sudo systemctl enable --now gitlab-runner
    sudo gitlab-runner verify
    ```

    La commande `verify` doit afficher `Verifying runner... is valid`. Dans GitLab, le runner apparaît dans
    **Assigned project runners** avec la mention **Online**.

7. **Désactiver les runners partagés pour ce projet.** Sans cette étape, GitLab peut encore envoyer des jobs sur ses
   propres runners et décompter des minutes.

    1. Dans **Settings**, **CI/CD**, **Runners**, ouvrir l'onglet **Instance**.
    2. Désactiver l'interrupteur **Turn on instance runners for this project**.

8. **Limiter les processus de test dans `.gitlab-ci.yml`.** Dans le modèle `.test-unit`, la commande de test reçoit
   l'option `--maxWorkers=4` :

    ```yaml
    - npm run test:cov -- --maxWorkers=4 $TEST_ARGS
    ```

    Sans elle, Jest lance une vingtaine de processus par job, dépasse le plafond de 6 Go et se fait arrêter
    (`SIGKILL`). Le fichier complet est [`.gitlab-ci.yml`](https://gitlab.com/kitaah/pme/-/blob/main/.gitlab-ci.yml).

9. **Lancer une pipeline et la surveiller.** Dans un second terminal, suivre la mémoire disponible :

    ```bash
    watch -n 2 free -h
    ```

    Dans GitLab, aller dans **Build**, **Pipelines**, **New pipeline**, choisir `main`. Ouvrir ensuite un job : la
    ligne `Running on ... via laptop` confirme que le runner de l'ordinateur l'exécute.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`/etc/gitlab-runner/config.toml`** | Configuration du runner : parallélité, limites de mémoire, mode privilégié. Il contient aussi le jeton : il ne se partage jamais. |
| **`.gitlab-ci.yml`** | Pipeline du projet. Le runner la lit via GitLab, sans la copier. |
| **Settings, CI/CD, Runners** | Page de GitLab où se crée, se met en pause et se supprime le runner, et où se coupent les runners partagés. |

## Commandes essentielles

| Commande | Description |
|---|---|
| **`sudo gitlab-runner verify`** | Vérifie que le runner est reconnu par GitLab. |
| **`sudo systemctl status gitlab-runner`** | Affiche l'état du service. |
| **`sudo journalctl -u gitlab-runner -f`** | Suit les logs du runner en direct (`Ctrl+C` pour quitter). |
| **`sudo systemctl stop gitlab-runner`** | Arrête le runner : plus aucun job n'est pris. |
| **`sudo systemctl start gitlab-runner`** | Démarre le runner. |
| **`make runner-dns`** | Indique si les DNS publics sont actifs dans `config.toml`. |
| **`make runner-dns-on`** | Active la ligne `dns` (DNS publics pour les conteneurs des jobs). Mot de passe `sudo` demandé. |
| **`make runner-dns-off`** | Met la ligne `dns` en commentaire : les jobs utilisent le DNS du réseau. Mot de passe `sudo` demandé. |
| **`watch -n 2 free -h`** | Affiche la mémoire de l'ordinateur toutes les deux secondes. La colonne utile est **disponible**. |
| **`docker stats --no-stream`**<br>**`--format "table {{.Name}}\t{{.MemUsage}}"`** | Affiche la mémoire utilisée par chaque conteneur en cours. |

Quelques symptômes courants et leur remède :

| Symptôme | Cause probable | Remède |
|---|---|---|
| **Jobs en « pending »** | Service arrêté ou ordinateur éteint, ou « Run untagged jobs » non coché | Démarrer le service, ou cocher l'option dans les réglages du runner. |
| **`Cannot connect to the Docker daemon`** | Mode privilégié absent | Vérifier `privileged = true` dans `config.toml`. |
| **`A jest worker process ... SIGKILL`** | Plafond de mémoire dépassé | Vérifier `--maxWorkers=4` dans `.gitlab-ci.yml`, sinon baisser `concurrent`. |
| **`The runner process was interrupted`** | Service redémarré pendant un job | Relancer le job (**Retry**). |
| **Ordinateur gelé, processus tués par `earlyoom`** | Mémoire saturée | Baisser `concurrent` à 3 ou 2, arrêter Minikube pendant la pipeline. |
| **Job arrêté après 5 minutes** | Ordinateur trop chargé | Baisser `concurrent`, fermer les applications gourmandes. |
| **`Could not resolve host`** dans un job, alors que le nom se résout sur l'ordinateur | DNS de la box qui ne répond pas aux conteneurs des jobs | Activer les DNS publics : `make runner-dns-on`. |
| **`Could not resolve host`** dans un job, sur un réseau d'école ou d'entreprise | DNS extérieurs bloqués par le réseau, alors que la ligne `dns` est active | Mettre la ligne en commentaire : `make runner-dns-off`. |
| **Avertissement `request_concurrency=1`** dans les logs | Réglage absent | Ajouter `request_concurrency = 4` dans `config.toml`. |

!!! warning "Attention"
    Redémarrer le service (`systemctl restart gitlab-runner`) pendant une pipeline interrompt les jobs en cours. Le
    runner relisant seul `config.toml`, un changement de réglage ne demande aucun redémarrage. Le jeton `glrt-...`
    est un secret : ne jamais l'écrire dans le dépôt ni le coller dans un message. En cas de fuite, le régénérer avec
    **Reset authentication token**, sur la page du runner dans GitLab.

!!! tip "Astuce"
    Pendant la première pipeline, garder `watch -n 2 free -h` ouvert. Si la mémoire disponible descend sous 4 Go,
    annuler la pipeline (**Cancel pipeline**) avant que l'ordinateur ne se bloque, puis baisser `concurrent`.

## Désactiver le runner : revenir aux runners partagés

Cette procédure ramène la pipeline sur les runners de GitLab, par exemple le jour de la soutenance. Elle ne supprime rien :
le runner peut être réactivé ensuite. Les pipelines déjà exécutées restent consultables dans GitLab, quel que soit le
runner qui les a lancées.

1. **Réactiver les runners partagés.** Dans **Settings**, **CI/CD**, **Runners**, ouvrir l'onglet **Instance**, puis
   activer **Turn on instance runners for this project**.
2. **Mettre le runner de l'ordinateur en pause.** Dans l'onglet **Assigned project runners**, cliquer sur le bouton
   **Pause** du runner `laptop`. Le runner reste enregistré, mais GitLab ne lui envoie plus de job.
3. **Arrêter le service sur l'ordinateur**, et l'empêcher de démarrer avec le système :

    ```bash
    sudo systemctl stop gitlab-runner
    sudo systemctl disable gitlab-runner
    ```

4. **Vérifier.** Lancer une pipeline sur `main` : dans le log d'un job, la ligne `Running with gitlab-runner` doit
   désigner un runner de GitLab, et non `laptop`.

!!! warning "Attention"
    Réactiver les runners partagés **avant** de mettre le runner en pause. Si les deux sont désactivés, aucun runner ne
    peut prendre les jobs : la pipeline reste en « pending » sans jamais démarrer. Les runners partagés étant
    décomptés du quota de 400 minutes, vérifier aussi qu'il reste assez de minutes avant de relancer une pipeline
    (**Usage Quotas** dans les réglages du groupe) : une pipeline complète en consomme une quinzaine.

**Réactiver le runner de l'ordinateur.** Faire les mêmes étapes dans l'ordre inverse : démarrer le service
(`sudo systemctl enable --now gitlab-runner`), cliquer sur **Resume** dans GitLab, puis désactiver de nouveau les
runners partagés.

**Supprimer définitivement le runner.** Dans GitLab, ouvrir la page du runner et cliquer sur **Delete runner**. Sur
l'ordinateur :

```bash
sudo gitlab-runner unregister --all-runners
sudo apt remove gitlab-runner
```

Sous Arch Linux, la seconde commande est `sudo pacman -R gitlab-runner`.

## Pour aller plus loin

- [Documentation de GitLab Runner](https://docs.gitlab.com/runner/)
- [Configuration avancée de `config.toml`](https://docs.gitlab.com/runner/configuration/advanced-configuration/)
- [Executor Docker](https://docs.gitlab.com/runner/executors/docker/)
- [Fonctionnement de la pipeline](fonctionnement.md)
- [Fiche GitLab CI](../outils/gitlab-ci.md)
