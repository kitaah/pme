# Déploiement sur une VM avec Terraform et Ansible

!!! note "Sans Terraform"
    Une version qui crée la VM à la main, sans Terraform, existe : [Déploiement sur une VM avec Ansible (sans Terraform)](vm-ansible-sans-terraform.md). Seule la création de la VM (partie 1) diffère.

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Déployer la pile complète (API, modération, frontend, Keycloak, PostgreSQL, NATS, Garage, observabilité) sur une machine virtuelle, de façon reproductible |
| **Machine cible** | Une machine virtuelle locale `pme-vm` (Ubuntu 24.04), sous KVM et libvirt |
| **Outil de création de la VM** | [Terraform](https://developer.hashicorp.com/terraform), lancé depuis l'ordinateur |
| **Outil de déploiement** | [Ansible](https://docs.ansible.com/), lancé depuis l'ordinateur |
| **Exécution sur la VM** | Minikube avec le pilote Docker : mêmes manifestes `k8s/`, mêmes cibles `make` que sur l'ordinateur |
| **Dossiers** | `infra/terraform/` (création de la VM) et `ansible/` (déploiement), à la racine du dépôt |
| **Statut de cette page** | Création de la VM, préparation d'Ansible, déploiement, accès au site, travail en équipe, changement de mot de passe et annexe pour un autre projet. Les points listés en fin de page restent à compléter |
| **Fiches outils** | [Terraform](../outils/terraform.md) et [Ansible](../outils/ansible.md) |
| **Au quotidien** | [Usage courant de la VM](usage-courant.md) : démarrer, arrêter, mettre à jour, dépanner |

## Description

Jusqu'ici, la pile tourne sur l'ordinateur, dans un cluster Minikube. Cette page décrit un déploiement sur une
**machine distincte**, pilotée à distance : c'est la situation d'un serveur en entreprise, à l'échelle d'un ordinateur.

**Le problème : un déploiement manuel ne se reproduit pas.**
Installer Docker, Minikube et les outils à la main, dans le bon ordre, avec les bonnes versions, est long et peu fiable.
Une étape oubliée donne une machine qui ne ressemble pas à la précédente.

**La réponse : décrire la machine et son installation dans des fichiers.**

- **La VM** est décrite dans des fichiers Terraform (`infra/terraform/`) : l'image officielle d'Ubuntu, la taille du
  disque, la mémoire, les processeurs, le réseau, et le fichier de configuration du premier démarrage
  (`ansible/vm/user-data.yaml`). Une commande, `terraform apply`, crée la VM ; `terraform destroy` la supprime.
- **Son installation** est décrite dans un *playbook* Ansible (`ansible/playbook.yml`), relançable autant de fois que
  nécessaire : une tâche déjà réalisée n'est pas refaite.

**Qui fait quoi.**
Terraform crée la machine, puis s'arrête dès qu'elle répond. Ansible la configure et y déploie la pile. Les deux outils
se lancent depuis l'ordinateur et se partagent le travail sans se marcher dessus.

**Pourquoi une VM sur l'ordinateur et pas un vrai serveur.**
Les runners de GitLab ne peuvent pas joindre une machine placée derrière le réseau de l'ordinateur. Le déploiement est donc lancé
depuis l'ordinateur, jamais depuis la pipeline. La pipeline garantit la qualité du code (tests, analyses, images, version) ;
Ansible garantit que le déploiement est reproductible.

**Définitions**

| Terme | Définition |
|---|---|
| **Ansible** | Outil qui configure des machines à distance en SSH, à partir de fichiers YAML. Rien n'est installé sur la machine cible : seul SSH et Python y sont nécessaires. |
| **ansible-vault** | Commande d'Ansible qui chiffre un fichier de secrets avec un mot de passe. Le fichier chiffré peut être versionné sans risque. |
| **AppArmor** | Mécanisme de sécurité de Linux qui limite les fichiers auxquels un programme peut accéder. Sous Mint et Ubuntu, il encadre les machines virtuelles lancées par libvirt. |
| **cloud-init** | Programme présent dans les images « cloud » d'Ubuntu. Au premier démarrage, il lit un fichier de configuration (`user-data`) : nom de la machine, utilisateur, clé SSH, paquets. |
| **Fichier d'état** | Fichier (`terraform.tfstate`) où Terraform note ce qu'il a créé. Il est propre à l'ordinateur et n'est jamais versionné. |
| **Fournisseur (provider)** | Module de Terraform qui sait parler à un système précis. Ici, `dmacvicar/libvirt`, pour libvirt. |
| **Image cloud** | Disque Ubuntu préinstallé, prévu pour être configuré par cloud-init. Elle n'a ni mot de passe ni utilisateur avant ce passage. |
| **Inventaire** | Fichier qui liste les machines que le playbook doit configurer, avec leur adresse. |
| **Jeton de déploiement** | Identifiant et mot de passe générés par GitLab pour un projet, avec un droit limité (ici la lecture du dépôt). Il n'appartient à aucune personne. |
| **KVM** | Technologie de virtualisation intégrée à Linux. |
| **libvirt** | Service qui gère les machines virtuelles KVM (création, démarrage, réseau, disques). `virsh` en est la commande. |
| **NAT** | Réseau privé où les machines sortent sur Internet par l'adresse de l'ordinateur, sans être joignables de l'extérieur. |
| **pipx** | Outil qui installe un programme Python dans son propre environnement isolé, sans toucher au Python du système. |
| **Playbook** | Fichier YAML qui décrit, dans l'ordre, ce qu'Ansible doit faire sur les machines. |
| **Pool de stockage** | Dossier géré par libvirt, où il range les disques des machines virtuelles. Sur cet ordinateur, le pool `images` pointe sur `/var/lib/libvirt/images`. |
| **qcow2** | Format de disque virtuel qui n'occupe sur l'ordinateur que l'espace réellement utilisé. |
| **Rôle** | Dossier Ansible qui regroupe les tâches d'un même thème (`base`, `application`, `verification`). |
| **SSH** | Protocole de connexion sécurisée à une machine distante, par clé plutôt que par mot de passe. |
| **Terraform** | Outil qui crée une infrastructure (ici une machine virtuelle) à partir de fichiers qui la décrivent, et qui sait la supprimer. |
| **Tunnel SSH** | Connexion SSH qui fait arriver un port de l'ordinateur sur un port de la machine distante : ici, les ports 80 et 443 du navigateur sur ceux de la VM. |

## Caractéristiques de la VM

| Élément | Valeur | Pourquoi |
|---|---|---|
| **Hyperviseur** | KVM avec libvirt | Intégré à Linux, pilotable en ligne de commande |
| **Système** | Ubuntu 24.04 LTS, image cloud | Même base que Linux Mint 22 |
| **Processeurs** | 4 | Minikube en exige 2 au minimum ; le reste sert au système et à la construction des images |
| **Mémoire** | 8 Go | 5 120 Mo pour Minikube (valeur `MINIKUBE_MEMORY` du Makefile), plus le système et Docker |
| **Disque** | 40 Go, alloués au fur et à mesure | Images Docker, nœud Minikube, volumes |
| **Réseau** | Réseau NAT `default` de libvirt (`192.168.122.0/24`) | Pas de conflit avec Docker (`172.17.0.0/16`) ni avec Minikube (`192.168.49.0/24`) |
| **Compte** | `deploy`, `sudo` sans mot de passe, connexion par clé SSH | Créé par cloud-init |

Docker dans la VM ne demande pas de virtualisation imbriquée : seuls des conteneurs tournent dans la VM.

## Prérequis

| Élément | Détail |
|---|---|
| **Ordinateur** | Linux (Mint 22 ou Ubuntu 24.04), 16 Go de mémoire ou plus, 6 processeurs ou plus conseillés, virtualisation matérielle activée, environ 45 Go d'espace disque libre |
| **Mot de passe Vault** | Celui du groupe (`pme` dans ce POC) : il déchiffre le fichier de secrets déjà présent dans le dépôt |
| **Dépôt** | Cloné sur l'ordinateur, avec le dossier `ansible/` (rôles, secrets chiffrés et `ansible/vm/user-data.yaml`) et le dossier `infra/terraform/` |
| **Terraform** | Installé à l'étape 7 de la partie 1 |
| **Ansible** | Installé à l'étape 1 de la partie 2 (inutile avant : Ansible ne sert qu'une fois la VM créée) |
| **Connexion Internet** | Pour télécharger l'image Ubuntu, Docker, Kubernetes, minikube, Istio et les images de conteneurs |

## Partie 1 : créer la VM

À faire une seule fois. Les commandes sont à lancer sur l'ordinateur (Linux Mint 22), dans un terminal.

### Étape 1 : vérifier l'ordinateur

La VM et le cluster Minikube local ne tournent pas en même temps : le cluster local occupe déjà beaucoup de mémoire.

Depuis la racine du dépôt :

```bash
make minikube-down
lsb_release -d
free -h
nproc
grep -Ec '(vmx|svm)' /proc/cpuinfo
```

| Commande | Résultat attendu |
|---|---|
| `make minikube-down` | Arrête le cluster local |
| `lsb_release -d` | `Linux Mint 22.x` (base Ubuntu 24.04) |
| `free -h` | 16 Go ou plus de mémoire au total |
| `nproc` | 6 processeurs ou plus conseillés (4 sont donnés à la VM) |
| `grep -Ec ...` | Un nombre supérieur à `0` : la virtualisation matérielle est active |

Si le dernier résultat est `0`, activer la virtualisation dans le BIOS (Intel VT-x ou AMD-V). Si l'ordinateur a moins de
16 Go de mémoire, ne pas créer de VM : la démonstration se fait sur le cluster local.

### Étape 2 : installer les outils de virtualisation

```bash
sudo apt install -y qemu-kvm libvirt-daemon-system libvirt-clients
sudo usermod -aG libvirt,kvm "$USER"
```

| Paquet | Rôle |
|---|---|
| `qemu-kvm` | Le moteur de virtualisation |
| `libvirt-daemon-system` et `libvirt-clients` | Le service libvirt et la commande `virsh` |

`usermod` ajoute ton compte aux groupes `libvirt` et `kvm`, ce qui permet d'utiliser `virsh` sans `sudo`.

**Les nouveaux groupes ne sont pris en compte qu'à l'ouverture d'une nouvelle session.** Fermer la session Cinnamon et la
rouvrir ne suffit pas toujours (l'ancienne session peut rester ouverte en arrière-plan). **Redémarrer l'ordinateur** est
le moyen sûr.

Après le redémarrage, vérifier :

```bash
id
```

La liste doit contenir `libvirt` et `kvm`.

### Étape 3 : vérifier libvirt

```bash
virsh --connect qemu:///system net-list --all
virsh --connect qemu:///system pool-list --all
```

- Le réseau `default` doit apparaître avec l'état `active`. S'il est inactif :

  ```bash
  virsh --connect qemu:///system net-start default
  virsh --connect qemu:///system net-autostart default
  ```

- La deuxième commande doit afficher un pool actif qui pointe sur `/var/lib/libvirt/images`. Sur l'ordinateur de ce
  projet, il s'appelle `images`, et c'est ce nom que lit `infra/terraform/main.tf`. S'il porte un autre nom (`default`,
  par exemple), remplacer `images` par ce nom dans les lignes `pool` et `base_volume_pool` de `main.tf`. Pour voir le
  dossier d'un pool : `virsh --connect qemu:///system pool-dumpxml NOM_DU_POOL`.

L'option `--connect qemu:///system` désigne le libvirt du système. Sans elle, `virsh` utilise un libvirt propre à
l'utilisateur, où la VM et le réseau n'existent pas.

### Étape 4 : créer la clé SSH de déploiement

```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_deploy -C deploy@pme-vm
```

`ssh-keygen` demande une phrase de passe : la renseigner est conseillé. Elle protège la clé si le fichier est volé.

| Fichier | Nature | Règle |
|---|---|---|
| `~/.ssh/id_ed25519_deploy.pub` | Clé **publique** | Peut être partagée et versionnée |
| `~/.ssh/id_ed25519_deploy` | Clé **privée** | Ne jamais la copier, l'envoyer ni la versionner |

Si la clé a une phrase de passe, la charger une fois par session de travail pour ne pas la retaper à chaque commande :

```bash
ssh-add ~/.ssh/id_ed25519_deploy
```

### Étape 5 : télécharger l'image de base

Terraform construit le disque de la VM à partir de l'image officielle d'Ubuntu : l'image reste intacte, la VM n'écrit que
ses propres modifications dans un second fichier. L'image doit se trouver dans le dossier du pool de libvirt, sous le nom
que lit `main.tf`.

```bash
( cd /var/lib/libvirt/images \
  && sudo curl -fLO https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img \
  && curl -fsSL https://cloud-images.ubuntu.com/noble/current/SHA256SUMS \
     | grep ' \*\?noble-server-cloudimg-amd64.img$' | sudo sha256sum -c - )
```

Les parenthèses lancent les commandes dans un sous-shell : le terminal reste dans le dossier où il était.

| Commande | Rôle |
|---|---|
| `curl -fLO ...` | Télécharge l'image (environ 600 Mo) dans le dossier des images de libvirt |
| `curl ... SHA256SUMS ... sha256sum -c -` | Vérifie la somme de contrôle de l'image. Le résultat doit se terminer par `OK` (ou `Réussi` en français) |

Vérifier que l'image est bien là. Le dossier n'est pas lisible sans `sudo` :

```bash
sudo ls -l /var/lib/libvirt/images/
```

Si la vérification de la somme de contrôle échoue, supprimer l'image
(`sudo rm /var/lib/libvirt/images/noble-server-cloudimg-amd64.img`) et recommencer.

### Étape 6 : écrire le fichier cloud-init

Le fichier `ansible/vm/user-data.yaml` du dépôt décrit la configuration au premier démarrage :

```yaml
#cloud-config
hostname: pme-vm
users:
  - name: deploy
    groups: [sudo]
    shell: /bin/bash
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    ssh_authorized_keys:
      - CLE_PUBLIQUE
packages: [qemu-guest-agent]
runcmd:
  - systemctl start qemu-guest-agent
```

| Clé | Effet |
|---|---|
| `hostname` | Nom de la machine : `pme-vm` |
| `users` | Crée le compte `deploy`, membre du groupe `sudo`, sans mot de passe pour `sudo` |
| `ssh_authorized_keys` | Clé publique autorisée à se connecter à ce compte |
| `packages` | Installe l'agent invité de QEMU. Terraform ne s'en sert pas ici : il lit l'adresse de la VM auprès du réseau de libvirt |
| `runcmd` | Démarre l'agent invité immédiatement |

Remplacer `CLE_PUBLIQUE` par le contenu de la clé publique, depuis la racine du dépôt :

```bash
sed -i "s|CLE_PUBLIQUE|$(cat ~/.ssh/id_ed25519_deploy.pub)|" ansible/vm/user-data.yaml
grep -c CLE_PUBLIQUE ansible/vm/user-data.yaml
grep ssh-ed25519 ansible/vm/user-data.yaml
```

- Le deuxième résultat doit être `0` : plus aucun marqueur à remplacer.
- Le troisième doit afficher une ligne `- ssh-ed25519 AAAA...`. Si une ligne contient `BEGIN OPENSSH PRIVATE KEY`, ne
  pas continuer : c'est la clé privée.

Ce fichier ne contient que la clé **publique** : il peut être versionné.

!!! note "Fichier déjà rempli avec la clé de quelqu'un d'autre"
    Si le fichier du dépôt contient déjà une ligne `- ssh-ed25519 AAAA...` (la clé de la personne qui l'a versionné), la
    commande `sed` ne trouve plus `CLE_PUBLIQUE` et ne change rien. Ouvrir alors le fichier et remplacer cette ligne par
    `- ` suivi du contenu de **ta** clé publique (`cat ~/.ssh/id_ed25519_deploy.pub`). Sans cela, ta clé ne peut pas se
    connecter à la VM.

### Étape 7 : installer Terraform et autoriser les disques de libvirt

Installer Terraform depuis le dépôt officiel de HashiCorp :

```bash
sudo apt-get update && sudo apt-get install -y gnupg software-properties-common
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(grep -oP '(?<=UBUNTU_CODENAME=).*' /etc/os-release) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y terraform
terraform version
```

Ces commandes installent Terraform pour tout l'ordinateur : elles se lancent depuis n'importe quel dossier.

Sous Linux Mint et Ubuntu, AppArmor encadre les machines virtuelles. Les disques que Terraform déclare par le pool de
libvirt ne sont pas autorisés d'office : sans la règle suivante, QEMU refuse d'ouvrir le disque
(`Could not open ... Permission denied`).

```bash
sudo mkdir -p /etc/apparmor.d/local/abstractions
echo '/var/lib/libvirt/images/** rwk,' | sudo tee /etc/apparmor.d/local/abstractions/libvirt-qemu
```

Cette règle est un réglage de l'ordinateur, hors du dépôt : à faire une fois par ordinateur. Elle autorise les machines
virtuelles à lire et écrire dans `/var/lib/libvirt/images/`, ce qui convient à un ordinateur de démonstration.

### Étape 8 : créer la VM avec Terraform

!!! warning "Une VM `pme-vm` créée à la main existe déjà ?"
    Terraform ne reprend pas une VM créée avec `virt-install` : le nom `pme-vm` est pris, et `apply` échoue. La supprimer
    d'abord, **avec son contenu** (cluster, données, comptes) : le déploiement sera à refaire à l'étape suivante.

    ```bash
    make vm-stop
    virsh --connect qemu:///system destroy pme-vm
    virsh --connect qemu:///system undefine pme-vm --remove-all-storage
    virsh --connect qemu:///system list --all
    ```

    `destroy` peut répondre que la VM n'est pas en marche : ignorer. La liste doit ensuite être vide, et
    `sudo ls /var/lib/libvirt/images/` ne doit plus contenir `pme-vm.qcow2`. L'image de base est conservée.

Depuis la racine du dépôt :

```bash
make vm-create
```

| Étape de la commande | Rôle |
|---|---|
| `terraform init` | Télécharge le fournisseur libvirt, dans la version fixée par `.terraform.lock.hcl` |
| `terraform apply` | Affiche le plan, puis crée la VM après confirmation. Le plan doit annoncer **3 ressources à créer** : le disque, le disque cloud-init et la VM. Répondre `yes`, puis compter une à deux minutes |

À la fin, Terraform affiche `Apply complete! Resources: 3 added` puis l'adresse de la VM, par exemple
`vm_ip = "192.168.122.235"`. Les ressources sont décrites dans la fiche [Terraform](../outils/terraform.md).

!!! note "Les mêmes commandes, sans `make`"
    `make vm-create` lance Terraform dans le dossier `infra/terraform`, d'où qu'on le lance. Pour utiliser Terraform
    directement, se placer dans ce dossier (`cd infra/terraform`) puis lancer `terraform init`, `terraform plan` et
    `terraform apply`. Lancé depuis la racine du dépôt, `terraform` ne trouve aucun fichier de configuration (il peut même y
    créer un fichier `terraform.tfstate` vide, à supprimer).

### Étape 9 : vérifier la VM et relever son adresse

Terraform a déjà affiché l'adresse (`vm_ip`). Pour la retrouver et vérifier l'état de la VM :

```bash
virsh --connect qemu:///system list --all
make vm-ip
```

- `list` doit montrer `pme-vm` à l'état `running`.
- `make vm-ip` affiche l'adresse de la VM, par exemple `192.168.122.100`, demandée à libvirt.

La VM a besoin d'une à deux minutes pour terminer cloud-init après son démarrage. Si `make vm-ip` n'affiche rien, la
relancer un peu plus tard.

### Étape 10 : premier accès en SSH

```bash
ssh -i ~/.ssh/id_ed25519_deploy deploy@ADRESSE_VM
```

!!! warning "L'adresse change d'une installation à l'autre"
    Dans toute cette page, `192.168.122.100` est un **exemple**. Le réseau de libvirt attribue l'adresse au démarrage : chaque
    personne obtient la sienne. Remplacer `ADRESSE_VM` (ici et dans les commandes suivantes) par l'adresse relevée à
    l'étape précédente. Il n'y a aucun fichier à modifier : l'inventaire d'Ansible (`ansible/inventaire.ini`) est **généré** à
    partir de l'adresse donnée par libvirt, avec `make vm-inventaire` (lancé aussi par `make vm-deploy`).

Si la VM a été recréée avec la même adresse, SSH affiche d'abord `REMOTE HOST IDENTIFICATION HAS CHANGED` : supprimer
l'ancienne empreinte avec `ssh-keygen -R ADRESSE_VM`. À la première connexion, SSH demande de confirmer l'empreinte de la VM : répondre `yes`. Le prompt doit devenir
`deploy@pme-vm:~$`. Vérifier la machine :

```bash
cloud-init status --wait
free -h
nproc
sudo whoami
exit
```

| Résultat | Valeur attendue |
|---|---|
| `cloud-init status --wait` | `status: done` (la commande attend la fin de la configuration, jusqu'à une minute) |
| `free -h` | Environ 7,8 Gi de mémoire |
| `nproc` | `4` |
| `sudo whoami` | `root`, sans demande de mot de passe |

`exit` ramène à l'ordinateur. **Les commandes Git et Ansible se lancent sur l'ordinateur, pas dans la VM** : le prompt
doit commencer par ton nom d'utilisateur et le nom de l'ordinateur, pas par `deploy@pme-vm`.

### Étape 11 : versionner les fichiers

Depuis la racine du dépôt, sur la branche de travail :

```bash
git branch --show-current
git status
git add ansible/vm/user-data.yaml infra/terraform
git commit -m "feat(ansible): create the VM with Terraform and libvirt"
```

`git status` ne doit lister ni `terraform.tfstate`, ni le dossier `.terraform/` : ils sont ignorés par
`infra/terraform/.gitignore`. Le fichier `.terraform.lock.hcl`, lui, se versionne : il fixe la version du fournisseur.

Le message suit la [convention de commits](../pipeline/convention-commits.md) : `ansible` fait partie des portées
autorisées.

### La VM au quotidien

| Action | Commande |
|---|---|
| Voir l'état | `virsh --connect qemu:///system list --all` |
| Démarrer la VM | `virsh --connect qemu:///system start pme-vm`. La pile redémarre seule (service `pme-resume`), compter quelques minutes |
| Démarrer la VM avec l'ordinateur | `virsh --connect qemu:///system autostart pme-vm` (facultatif : sans cela, la VM reste arrêtée après un redémarrage de l'ordinateur). Terraform la décrit sans démarrage automatique : un `terraform apply` le retire |
| Arrêter proprement la VM | `virsh --connect qemu:///system shutdown pme-vm` |
| Prendre un instantané avant un test risqué | `virsh --connect qemu:///system snapshot-create-as pme-vm avant-test` (de préférence VM arrêtée) |
| Revenir à l'instantané | `virsh --connect qemu:///system snapshot-revert pme-vm avant-test` |
| Tout supprimer | `make vm-destroy` (confirmation demandée) |
| Recréer une VM neuve | `make vm-create`, puis `make vm-deploy` |

`make vm-destroy` (donc `terraform destroy`) supprime la VM et ses disques, mais garde l'image de base. Les dossiers `infra/terraform/` et
`ansible/vm/` sont versionnés : ils permettent de recréer la VM à l'identique. Une VM recréée est vide : il faut relancer
`make vm-deploy`, puis importer de nouveau son certificat dans le navigateur.

!!! warning "Attention"
    Le fichier `infra/terraform/terraform.tfstate` est le registre de ce que Terraform a créé. Ne pas le supprimer : sans
    lui, Terraform ne connaît plus la VM et `terraform apply` échoue, car le nom `pme-vm` est déjà pris. Après un
    `make vm-stop`, un `terraform apply` redémarre la VM, car sa description dit qu'elle doit tourner. Avant de valider
    un `apply`, lire le plan : la mention `must be replaced` annonce que la VM sera détruite puis recréée.

Une fois le dossier `ansible/` en place, la section « Raccourcis `make` » ci-dessous remplace les commandes de démarrage et
d'arrêt par des commandes plus courtes (`make vm-start`, `make vm-stop`).

### Raccourcis `make`

Les opérations de tous les jours ont une commande `make`, définie à la fin du `Makefile`. Elles
se lancent depuis la racine du dépôt. `make vm-help` les liste. Les scénarios courants (séance de démonstration, mise à jour,
dépannage) sont dans la page [Usage courant de la VM](usage-courant.md).

| Commande | Ce qu'elle fait |
|---|---|
| **`make vm-create`** | Crée la VM avec Terraform (`init`, puis `apply` : le plan est affiché, `yes` à confirmer). À faire une fois |
| **`make vm-destroy`** | Supprime la VM et ses disques avec Terraform, contenu compris. Confirmation demandée |
| **`make vm-start`** | Démarre la VM et attend qu'elle réponde en SSH. La pile remonte ensuite seule |
| **`make vm-stop`** | Ferme le tunnel s'il est ouvert, arrête proprement la VM et attend qu'elle soit réellement arrêtée (message « VM pme-vm arrêtée ») |
| **`make vm-ip`** | Affiche l'adresse de la VM, demandée à libvirt |
| **`make vm-inventaire`** | Écrit cette adresse dans `ansible/inventaire.ini` (fichier généré, non versionné). `make vm-deploy` le fait lui-même |
| **`make vm-status`** | Affiche l'état de la VM, son adresse et les pods de l'application |
| **`make vm-ssh`** | Ouvre une session SSH sur la VM |
| **`make vm-deploy`** | Lance le playbook (partie 3, étape 2). Demande le mot de passe Vault. |
| **`make vm-tunnel`** | Ouvre le tunnel SSH des ports 80 et 443 (partie 4, étape 2). Refuse de démarrer si ces ports sont déjà pris, et avertit si les pods ne sont pas encore prêts |
| **`make vm-tunnel-stop`** | Ferme le tunnel depuis un autre terminal, si le terminal du tunnel est perdu (`make vm-stop` le ferme aussi ; sinon `Ctrl+C` suffit) |
| **`make vm-hpa`** | Suit l'autoscaling sur la VM : charge actuelle, cible et nombre de pods. `Ctrl+C` pour quitter |
| **`make vm-charge`** | Test de montée en charge sur la VM, en 2 à 4 minutes : charge k6, pods ajoutés par l'autoscaler, perte d'un pod, bilan. Rien à saisir |
| **`make vm-k9s`** | Ouvre k9s sur la VM : interface en terminal pour suivre les pods, leurs logs et les événements. `q` pour quitter |
| **`make vm-ingress-restart`** | Redémarre Traefik sur la VM. À lancer en cas de `502 Bad Gateway` partout |
| **`make vm-mesh-renew`** | Renouvelle les certificats du maillage Istio sur la VM. À lancer en cas de `CertificateExpired` ou de pods en erreur après une pause de la VM |

La réinitialisation des données ne fait volontairement pas partie de ces commandes : c'est une opération rare, décrite
pas à pas dans cette page.

L'adresse de la VM (variable `ADRESSE_VM`) n'est saisie nulle part : elle est demandée à libvirt à chaque commande. La VM doit donc
être démarrée. L'adresse peut aussi être donnée à la volée : `make vm-ssh ADRESSE_VM=192.168.122.100`.

Un usage courant d'une séance de démonstration :

```bash
make minikube-down    # le cluster local libère les ports 80 et 443
make vm-start         # démarre la VM, attend SSH
make vm-status        # les pods repassent en Running en quelques minutes
make vm-tunnel        # laisser ce terminal ouvert, puis ouvrir https://pme.localhost
```

Pour terminer : `make vm-stop`, qui ferme aussi le tunnel (ou `Ctrl+C` dans le terminal du tunnel, puis `make vm-stop`).

!!! note "À savoir"
    Les réglages se changent en ligne de commande, comme pour les autres cibles : `make vm-start VM_NAME=autre-vm`.
    Les variables sont définies au début de la section « Machine virtuelle » du `Makefile` : `ADRESSE_VM`, `VM_NAME`, `VM_USER`, `VM_KEY`, `VM_CONNECT`, `VM_REPO`.

## Partie 2 : préparer Ansible

Le jeton de déploiement GitLab et le fichier de secrets chiffré existent déjà pour ce projet : il n'y a rien à créer, seulement
à installer Ansible et à tester la connexion. Pour reproduire la mise en place dans un autre projet, voir l'annexe.

### Étape 1 : installer Ansible sur l'ordinateur

```bash
sudo apt install -y pipx
pipx ensurepath
```

**Fermer puis rouvrir le terminal** : `pipx ensurepath` modifie le chemin des programmes, pris en compte à l'ouverture
d'un nouveau terminal. Puis :

```bash
pipx install --include-deps ansible
ansible --version
ansible-galaxy collection list | grep community.general
```

- `--include-deps` expose aussi les commandes des dépendances, dont `ansible-playbook` et `ansible-vault`.
- `ansible --version` affiche la version d'`ansible-core` (2.21 au moment de l'écriture).
- La dernière commande doit afficher `community.general`, la collection qui fournit le module du pare-feu. Elle est
  incluse dans le paquet `ansible` : rien d'autre à installer. L'avertissement sur `_protomatter` est sans conséquence.

### Étape 2 : le dossier `ansible/`

```
ansible/
  ansible.cfg                       réglages : inventaire, utilisateur, clé SSH
  inventaire.ini                    adresse de la VM, généré par `make vm-inventaire` (non versionné)
  playbook.yml                      ordre d'exécution : base, application, verification
  vault.exemple.yml                 modèle de secrets, pour un autre projet (annexe)
  group_vars/all/
    vars.yml                        réglages communs (chemins, versions, ressources)
    vault.yml                       secrets, chiffré, déjà dans le dépôt
  roles/
    base/tasks/main.yml             Docker, kubectl, minikube, pare-feu
    application/
      tasks/main.yml                dépôt, .env, cluster, secrets, images, déploiement
      templates/env.j2              modèle du fichier .env
      templates/pme-resume.service.j2   service de relance au démarrage
    verification/tasks/main.yml     attente des déploiements, tests de fumée, rapatriement
  vm/user-data.yaml                 création de la VM (partie 1)
```

Les trois rôles s'exécutent dans cet ordre :

| Rôle | Contenu | Droits |
|---|---|---|
| `base` | Paquets, Docker CE avec buildx, kubectl, minikube, k9s, k6, groupe `docker`, pare-feu (seul le port 22 est ouvert) | `sudo` |
| `application` | Récupération du dépôt, fichier `.env`, Helm, cluster Minikube, secrets chiffrés, images, déploiement, service de relance | Compte `deploy` |
| `verification` | Attente des déploiements, `make smoke`, rapatriement du certificat et du `.env` | Compte `deploy` |

Les tâches d'installation ne sont pas refaites si elles sont déjà réalisées. Seules `make seal`, `make image` et
`make deploy` sont rejouées à chaque lancement (rapides si rien n'a changé).

**Réglages à connaître**

| Fichier | Réglage | Valeur | Rôle |
|---|---|---|---|
| `ansible.cfg` | `inventory`, `remote_user`, `private_key_file` | `inventaire.ini`, `deploy`, `~/.ssh/id_ed25519_deploy` | Évite de répéter l'inventaire, l'utilisateur et la clé à chaque commande |
| `ansible.cfg` | `host_key_checking` | `True` | Refuse une machine dont l'empreinte SSH n'a jamais été validée : se connecter une fois à la main (partie 1, étape 10) |
| `ansible.cfg` | `ServerAliveInterval` | `30` | Garde la connexion SSH vivante pendant les longues tâches |
| `inventaire.ini` | `ansible_host` | Adresse de la VM | Générée par `make vm-inventaire` : ne pas la modifier à la main |
| `group_vars/all/vars.yml` | `repo_url` | `https://…@gitlab.com/kitaah/pme.git` | Dépôt cloné sur la VM : à adapter si le projet GitLab est différent |
| `group_vars/all/vars.yml` | `repo_version` | `main` | Branche déployée |
| `group_vars/all/vars.yml` | `minikube_memory`, `minikube_cpus` | `5120`, `2` | Ressources du cluster (valeurs du Makefile) |
| `group_vars/all/vars.yml` | `minikube_version` | `1.38.1` | Version du paquet minikube installé. Si le téléchargement échoue (erreur 404), la remplacer par une version publiée |
| `group_vars/all/vars.yml` | `k9s_version` | `0.51.0` | Version du paquet k9s installé. Si le téléchargement échoue (erreur 404), la remplacer par une version publiée |
| `group_vars/all/vars.yml` | `k6_version` | `1.4.0` | Version du paquet k6 installé, pour le test de montée en charge (`make vm-charge`). Même version que le job `test:performance` |
| `group_vars/all/vars.yml` | `kubectl_minor` | `v1.35` | Version mineure du dépôt Kubernetes pour `kubectl` : un écart d'une version avec le cluster est toléré |
| `group_vars/all/vars.yml` | `local_output_dir` | `~/pme-vm` | Dossier de l'ordinateur où sont rapatriés le certificat et le `.env`, hors du dépôt |

### Étape 3 : tester la connexion

Le fichier de secrets (`group_vars/all/vault.yml`) est déjà dans le dépôt, chiffré. Le mot de passe Vault est celui du
groupe : `pme` dans ce POC. L'inventaire, lui, n'est pas dans le dépôt : il faut le générer (la VM doit être démarrée), puis
tester depuis le dossier `ansible/` :

```bash
make vm-inventaire
cd ansible
ansible all -m ping --ask-vault-pass
```

`--ask-vault-pass` est nécessaire : Ansible charge les variables de `group_vars/all/`, dont le fichier chiffré, même
pour une simple commande. Le résultat attendu :

```
pme-vm | SUCCESS => {
    "changed": false,
    "ping": "pong"
}
```

| Message d'erreur | Cause probable |
|---|---|
| `Attempting to decrypt but no vault secrets found` | `--ask-vault-pass` oublié |
| `Decryption failed` | Mauvais mot de passe Vault |
| `Permission denied (publickey)` | Clé non chargée (`ssh-add ~/.ssh/id_ed25519_deploy`) ou différente de celle du `user-data` |
| `Host key verification failed` | Première connexion jamais validée : se connecter une fois à la main (partie 1, étape 10) et répondre `yes` |
| `Connection timed out` | VM arrêtée, ou adresse de `inventaire.ini` périmée : `make vm-start`, puis `make vm-inventaire` |

## Partie 3 : déployer la pile

### Étape 1 : arrêter le cluster local

Le cluster Minikube de l'ordinateur et la VM ne tournent pas en même temps : le premier occupe de la mémoire et les ports 80 et
443, dont le tunnel d'accès a besoin (partie 4).

Depuis la racine du dépôt :

```bash
make minikube-down
```

### Étape 2 : lancer le playbook

Depuis la racine du dépôt :

```bash
cd ansible
ansible-playbook playbook.yml --ask-vault-pass
```

Le premier lancement prend de 10 à 20 minutes. Le terminal doit rester ouvert jusqu'à la fin. Ansible n'affiche rien
pendant les longues tâches (création du cluster, construction des images) : la sortie de `make` n'apparaît qu'à la fin de
chaque tâche.

Ce que fait le playbook, dans l'ordre :

| Rôle | Tâche | Effet |
|---|---|---|
| `base` | Paquets, dépôts Docker et Kubernetes | Installe `git`, `make`, `curl`, Docker CE avec buildx, `kubectl` |
| `base` | minikube | Installe le paquet `.deb` officiel, à la version fixée dans `vars.yml` |
| `base` | Groupe `docker`, nouvelle connexion SSH | Autorise `deploy` à utiliser Docker |
| `base` | Pare-feu | Autorise le port 22 puis refuse toutes les autres entrées |
| `application` | Dépôt | Clone la branche `main` avec le jeton de déploiement |
| `application` | `.env` | Écrit le fichier **une seule fois**, depuis le Vault |
| `application` | Helm, cluster | `make helm`, puis `make minikube-up` si aucun cluster n'existe |
| `application` | Secrets | `make kubeseal`, puis `make seal` à chaque lancement |
| `application` | Images et déploiement | `make image`, puis `make deploy` |
| `application` | Redémarrage | `make restart`, si le cluster existait déjà et que le code a changé |
| `application` | Service de relance | Installe et active `pme-resume.service` |
| `verification` | Contrôles | Attend les déploiements, lance `make smoke`, rapatrie le certificat et `.env` |

Le playbook peut être relancé autant de fois que nécessaire : une tâche déjà réalisée n'est pas refaite. Les commandes
`make` qui ne sont pas idempotentes (`make seal`, `make image`, `make deploy`) sont rejouées à chaque lancement et sont
signalées comme `changed`.

!!! tip "Raccourci"
    `make vm-deploy` lance la même commande depuis la racine du dépôt, après avoir régénéré l'inventaire (`make vm-inventaire`).
    La commande directe ne le fait pas : si l'adresse de la VM a changé, lancer d'abord `make vm-inventaire`.

### Étape 3 : lire le résultat

La dernière ligne, `PLAY RECAP`, résume l'exécution. Exemple, avec les nombres obtenus lors du premier déploiement :

```
PLAY RECAP ***************
pme-vm : ok=27   changed=21   unreachable=0    failed=0    skipped=1    rescued=0    ignored=0
```

| Compteur | Signification |
|---|---|
| `ok` | Tâches exécutées sans erreur |
| `changed` | Tâches qui ont modifié la VM |
| `unreachable` | La VM n'a pas pu être jointe : doit rester à `0` |
| `failed` | Tâches en erreur : doit rester à `0` |
| `skipped` | Tâches ignorées parce que leur condition n'était pas remplie (par exemple le redémarrage sur un cluster neuf) |

Si une tâche échoue, le message `fatal:` indique laquelle et pourquoi. Corriger la cause, puis relancer la même commande.

Pour vérifier l'état de la pile sur la VM :

```bash
ssh -i ~/.ssh/id_ed25519_deploy deploy@ADRESSE_VM 'kubectl -n pme get pods'
```

Tous les pods doivent être `Running` et prêts (`1/1`).

Les fichiers rapatriés (`~/pme-vm/pme-ca.crt` et `~/pme-vm/env`) sont dans le dossier personnel, hors du dépôt : ils ne
sont jamais versionnés.

## Partie 4 : accéder au site depuis l'ordinateur

Les navigateurs envoient toujours les noms en `.localhost` vers la machine locale. Un réglage du fichier `/etc/hosts`
ne peut donc pas les rediriger vers la VM. On fait arriver les ports 80 et 443 de l'ordinateur sur ceux de la VM par un
**tunnel SSH**. Sur la VM, Minikube publie déjà l'ingress sur `127.0.0.1:80` et `127.0.0.1:443`.

### Étape 1 : importer le certificat de la VM dans le navigateur (une seule fois)

Chaque cluster crée sa **propre autorité de certification** quand cert-manager s'installe. Le certificat de la VM
(`~/pme-vm/pme-ca.crt`) est donc différent de celui du cluster local (`pme-ca.crt` à la racine du dépôt). Sans import, le
navigateur affiche un avertissement de sécurité.

- **Firefox** : *Paramètres* > *Vie privée et sécurité* > *Afficher les certificats* > onglet *Autorités* > *Importer*.
  Choisir `~/pme-vm/pme-ca.crt` et cocher *Confirmer cette AC pour identifier des sites web*.
- **Chrome** : *Paramètres* > *Confidentialité et sécurité* > *Sécurité* > *Gérer les certificats* > onglet *Autorités* >
  *Importer*. Choisir le même fichier et cocher l'option de confiance pour identifier des sites web.

Les deux autorités (cluster local et VM) peuvent rester importées en même temps. Si le cluster de la VM est recréé, il
génère une nouvelle autorité : rapatrier le nouveau certificat (le playbook le fait) et le réimporter.

### Étape 2 : ouvrir le tunnel (à chaque démonstration)

Le cluster local doit être arrêté (`make minikube-down`) : il occupe les ports 80 et 443 de l'ordinateur.

```bash
sudo ssh -N -i ~/.ssh/id_ed25519_deploy -L 80:127.0.0.1:80 -L 443:127.0.0.1:443 deploy@ADRESSE_VM
```

| Élément | Rôle |
|---|---|
| `sudo` | Les ports 80 et 443 sont privilégiés : seul `root` peut les ouvrir |
| `-N` | Ne lance aucune commande sur la VM : le tunnel seul |
| `-o ExitOnForwardFailure=yes` | Arrête la commande avec une erreur si un port ne peut pas être ouvert (ajouté par `make vm-tunnel`) |
| `-i ~/.ssh/id_ed25519_deploy` | Clé de déploiement. Le `~` est développé par le shell **avant** `sudo` : c'est bien ta clé |
| `-L 80:127.0.0.1:80` | Le port 80 de l'ordinateur arrive sur le port 80 de la VM |
| `-L 443:127.0.0.1:443` | Le port 443 de l'ordinateur arrive sur le port 443 de la VM |

La première fois, SSH demande de confirmer l'empreinte de la VM pour le compte `root` : répondre `yes`. Le terminal reste
ensuite sans rien afficher : c'est le fonctionnement normal d'un tunnel. **Le laisser ouvert** tant que le site est utilisé.
`Ctrl+C` ferme le tunnel.

Avant d'ouvrir le site, vérifier que les pods de la VM sont tous prêts (`make vm-status`) : juste après un démarrage, le navigateur
affiche sinon une erreur de connexion. `make vm-tunnel` avertit si ce n'est pas le cas. Ensuite, recharger la page.

Si la clé a une phrase de passe, `ssh` la demande dans ce terminal : l'agent SSH de ta session n'est pas transmis à `sudo`.

Aucun réglage système permanent n'est fait : abaisser `net.ipv4.ip_unprivileged_port_start` ouvrirait les ports 80 à 1023
à tous les programmes de l'ordinateur.

### Étape 3 : ouvrir le site

| Adresse | Contenu |
|---|---|
| `https://pme.localhost` | L'application |
| `https://keycloak.localhost` | Connexion et administration Keycloak |

Les autres interfaces suivent le même schéma : `https://adminer.localhost`, `https://grafana.localhost`,
`https://prometheus.localhost`, `https://alloy.localhost`, `https://garage.localhost` et `https://garage-admin.localhost`.

Pour contrôler la chaîne de certificats sans passer par le navigateur :

```bash
curl --cacert ~/pme-vm/pme-ca.crt -I https://pme.localhost
```

Une réponse `HTTP/2 200` confirme que le tunnel, l'ingress et le certificat fonctionnent.

## Travailler en équipe

Le déploiement est pensé pour que chaque membre du groupe puisse créer **sa propre VM** et la déployer, avec les mêmes
fichiers.

| Élément | Partagé ou personnel | Détail |
|---|---|---|
| Dossier `ansible/` | Partagé, versionné | Rôles, playbook, réglages : identiques pour tout le monde |
| `group_vars/all/vault.yml` | Partagé, versionné, **chiffré** | Un seul fichier de secrets pour le projet |
| Mot de passe Vault | Partagé, **hors du dépôt** | `pme` dans ce POC. Hors POC : un mot de passe fort, transmis au groupe par un moyen sûr (gestionnaire de mots de passe d'équipe) |
| Jeton de déploiement GitLab | Partagé, dans le Vault | Il appartient au **projet**, pas à une personne : il continue de fonctionner si son créateur quitte le groupe |
| VM `pme-vm` | Personnelle | Chacun crée la sienne sur son ordinateur (partie 1) |
| Clé SSH `id_ed25519_deploy` | Personnelle | Une paire par personne, jamais partagée |
| Adresse de la VM (`inventaire.ini`) | Personnelle, **générée**, non versionnée | Écrite par `make vm-inventaire` à partir de libvirt |
| `.env` de la VM | Personnel, jamais versionné | Écrit par Ansible sur chaque VM à partir du Vault |

**Pour la première personne** (celle qui a créé le jeton et le fichier de secrets) : voir l'annexe. Le mot de passe Vault est
communiqué au groupe (ici `pme`, valeur de démonstration).

**Pour les autres membres**, le fichier `vault.yml` est déjà dans le dépôt : il suffit de le récupérer avec `git pull`, puis
de créer sa VM (partie 1) et de tester la connexion (partie 2, étape 3) avec le mot de passe Vault partagé. Il n'y a ni
jeton à recréer ni fichier de secrets à remplir.

Un fichier versionné contient une valeur propre à chaque personne : `ansible/vm/user-data.yaml` (clé publique SSH). Chaque
membre le modifie **sur son ordinateur** (partie 1, étape 6) et ne commite pas cette modification, pour ne pas écraser celle des
autres. Avant un commit, vérifier avec `git status` qu'il n'y figure pas. L'adresse de la VM, elle, n'est dans aucun fichier
versionné : `ansible/inventaire.ini` est généré (`make vm-inventaire`) et ignoré par Git.

!!! note "Dans ce POC"
    Le mot de passe Vault vaut `pme`, comme les mots de passe des services : les membres du groupe n'ont donc rien à se
    transmettre. Ce choix est cohérent avec `env.example`, qui n'utilise que des valeurs de démonstration. Le fichier ne
    contient aucun secret réel : le jeton de déploiement GitLab ne donne qu'un accès en lecture au dépôt, que les membres
    ont déjà. En dehors d'un POC, le mot de passe Vault serait un mot de passe fort, partagé par un gestionnaire de
    mots de passe d'équipe.

**Pourquoi un mot de passe partagé.** Un fichier Ansible Vault est chiffré avec un seul mot de passe : plusieurs
personnes ne peuvent pas avoir chacune le leur sur le même fichier. C'est la pratique courante avec cet outil. Pour une
équipe plus grande ou une production, on remplacerait Ansible Vault par [SOPS](https://github.com/getsops/sops), qui chiffre un
fichier pour plusieurs personnes à la fois (une clé par personne), ou par un gestionnaire de secrets (HashiCorp Vault,
coffre-fort d'un fournisseur cloud).

!!! warning "Attention"
    Le fichier chiffré reste dans l'historique Git. Si le mot de passe Vault est divulgué, le changer avec
    `ansible-vault rekey` ne suffit pas : l'ancien fichier reste lisible avec l'ancien mot de passe. Il faut aussi
    changer les secrets eux-mêmes (partie « Changer un mot de passe », ci-dessous).

Changer le mot de passe Vault, sans toucher au contenu :

```bash
cd ansible
ansible-vault rekey group_vars/all/vault.yml
```

La commande demande l'ancien mot de passe, puis le nouveau (deux fois). Le commiter, puis prévenir le groupe.

## Changer un mot de passe après le premier déploiement

Modifier une valeur du Vault **ne change rien sur une VM déjà déployée**, pour deux raisons :

- Ansible écrit le `.env` de la VM **une seule fois** (`force: false`) : un second lancement retrouve le fichier et le
  laisse tel quel. Réécrire le `.env` sans autre précaution casserait les services, dont les mots de passe de bases sont
  générés et fixés à la création des volumes.
- PostgreSQL, Keycloak et Grafana enregistrent leurs comptes dans leurs données, à leur premier démarrage. Un nouveau
  mot de passe n'est pris en compte que sur des volumes neufs.

Il faut donc repartir de volumes vides. **Les données de la VM sont perdues** (annonces, photos, comptes créés dans
Keycloak) : c'est sans conséquence sur une VM de démonstration.

**Étape 1 : modifier le Vault.** Depuis le dossier `ansible/` :

```bash
EDITOR=nano ansible-vault edit group_vars/all/vault.yml
```

Saisir le mot de passe Vault. Le fichier s'ouvre en clair : modifier les valeurs voulues, enregistrer (`Ctrl+O`, `Entrée`),
quitter (`Ctrl+X`). Le fichier est rechiffré automatiquement. Vérifier :

```bash
ansible-vault view group_vars/all/vault.yml --ask-vault-pass | grep -E "postgres|nats|keycloak|grafana"
```

**Étape 2 : supprimer le `.env` et les données sur la VM.** Depuis l'ordinateur, en une seule commande :

```bash
ssh -i ~/.ssh/id_ed25519_deploy deploy@ADRESSE_VM 'cd petite-maison-poc && rm -f .env && make undeploy'
```

| Élément | Effet |
|---|---|
| `rm -f .env` | Supprime l'ancien fichier, pour qu'Ansible en écrive un nouveau |
| `make undeploy` | Supprime l'application et ses volumes. Le cluster Minikube est conservé |

La commande peut durer jusqu'à trois minutes. Vérifier que tout a disparu :

```bash
ssh -i ~/.ssh/id_ed25519_deploy deploy@ADRESSE_VM 'cd petite-maison-poc && ls -a | grep "^.env$"; kubectl get pv; kubectl get ns pme'
```

Aucune ligne pour `.env`, `No resources found` pour les volumes, et `NotFound` pour le namespace `pme`.

**Étape 3 : relancer le playbook.** Fermer d'abord le tunnel SSH s'il est ouvert (`Ctrl+C`), puis :

```bash
cd ansible
ansible-playbook playbook.yml --ask-vault-pass
```

Le cluster existe déjà : le déploiement est plus court que le premier (5 à 10 minutes). Ansible réécrit le `.env`, `make seal`
génère à nouveau les secrets (clés Garage, comptes de bases) et l'application est redéployée sur des volumes neufs.

**Étape 4 : vérifier.**

```bash
ssh -i ~/.ssh/id_ed25519_deploy deploy@ADRESSE_VM 'cd petite-maison-poc && grep -E "^(POSTGRES|NATS|KEYCLOAK_ADMIN|GRAFANA_ADMIN)" .env'
```

Les valeurs doivent être les nouvelles. Se connecter ensuite à Keycloak (`https://keycloak.localhost`) et à Grafana avec
le nouveau mot de passe : l'ancien doit être refusé.

!!! tip "Astuce"
    Pour lancer une commande sur la VM sans s'y connecter, la passer entre apostrophes à la suite de `ssh`. Elle s'exécute,
    affiche son résultat et rend la main. Avec une session interactive, les commandes tapées pendant la connexion peuvent
    se perdre.

## Annexe : mettre en place Ansible dans un autre projet

**Cette annexe ne sert pas pour ce projet.** Ici, le jeton de déploiement existe déjà et le fichier de secrets chiffré est
dans le dépôt : un nouveau membre n'a rien à créer (voir « Travailler en équipe »). Elle décrit comment reproduire la mise en
place dans un **nouveau projet**, ou individuellement, avec ses propres secrets. Le modèle `ansible/vault.exemple.yml` n'est
conservé que pour cet usage.

Prérequis : un compte GitLab avec un rôle qui permet de créer un jeton de déploiement (Maintainer). Ordre à suivre : les
étapes 1 et 2 de cette annexe, puis les parties 2 et 3 (le test de connexion a besoin du fichier de secrets), puis l'étape 3
de cette annexe, une fois le premier déploiement réussi. Les commandes se lancent depuis le dossier `ansible/`, sauf
indication contraire.

### Étape 1 : créer le jeton de déploiement GitLab

La VM récupère le code depuis GitLab. Elle utilise un **jeton de déploiement** (*deploy token*) : un identifiant et un mot
de passe générés par GitLab, limités à la **lecture** du dépôt. La VM ne peut donc rien y modifier.

1. Dans GitLab, ouvrir le projet, puis *Settings* > *Repository* > *Deploy tokens* > *Add token*.
2. Nom : `pme-vm`. Cocher uniquement `read_repository`. Laisser l'expiration vide ou la fixer.
3. Valider, puis noter le **nom d'utilisateur** (de la forme `gitlab+deploy-token-123456`) et le **jeton**. Le jeton
   n'est affiché qu'une seule fois.

### Étape 2 : créer le fichier des secrets

Depuis la racine du dépôt :

```bash
cd ansible
cp vault.exemple.yml group_vars/all/vault.yml
```

Le fichier contient dix variables :

| Variable | Contenu |
|---|---|
| `vault_gitlab_deploy_user`, `vault_gitlab_deploy_token` | Identifiant et jeton du jeton de déploiement (étape précédente) |
| `vault_postgres_user`, `vault_postgres_password` | Compte d'administration de PostgreSQL |
| `vault_nats_user`, `vault_nats_password` | Compte de NATS |
| `vault_keycloak_admin`, `vault_keycloak_admin_password` | Compte d'administration de Keycloak |
| `vault_grafana_admin`, `vault_grafana_admin_password` | Compte d'administration de Grafana |

Les autres secrets du `.env` (clés Garage, mots de passe des comptes de bases de données) ne sont pas à renseigner :
`make seal` les génère sur la VM au premier lancement.

Ouvrir `group_vars/all/vault.yml` dans un éditeur (`nano group_vars/all/vault.yml`, ou l'éditeur de l'IDE) et remplacer
les deux premières lignes par les valeurs de l'étape précédente :

```yaml
vault_gitlab_deploy_user: gitlab+deploy-token-123456
vault_gitlab_deploy_token: le_jeton_copié_depuis_gitlab
```

Les autres lignes sont déjà à leur valeur de démonstration : **`pme`** pour les identifiants et pour les quatre mots de
passe (PostgreSQL, NATS, Keycloak, Grafana). Dans ce POC, il n'y a rien d'autre à modifier.

!!! note "Dans ce POC"
    Le mot de passe Vault et les mots de passe des services valent tous `pme` : ce sont des valeurs de démonstration,
    pour des VM locales non joignables depuis l'extérieur. En dehors d'un POC, remplacer les quatre mots de passe par
    des mots de passe forts et communiquer celui du Vault hors du dépôt.

Si les mots de passe sont remplacés, les choisir faits de lettres et de chiffres : les caractères `:`, `#` et les
guillemets cassent le format YAML. Ils peuvent être différents de ceux du `.env` du cluster local : les deux
environnements sont indépendants.

Vérifier qu'aucune valeur d'exemple ne reste :

```bash
grep -c "A_REMPLACER\|deploy-token-000000" group_vars/all/vault.yml
```

Le résultat doit être `0`. Puis chiffrer le fichier :

```bash
ansible-vault encrypt group_vars/all/vault.yml
```

La commande demande un **mot de passe Vault** (deux fois) : saisir `pme`, la valeur de démonstration du projet. Rien ne
s'affiche pendant la saisie. Il sera demandé à chaque lancement d'Ansible. En dehors d'un POC, choisir un mot de passe fort et
le conserver dans un gestionnaire de mots de passe : il ne peut pas être récupéré. Vérifier le résultat :

```bash
head -1 group_vars/all/vault.yml
```

La ligne affichée doit être `$ANSIBLE_VAULT;1.1;AES256` : le fichier est chiffré et peut être versionné. Tant qu'il est en
clair, il ne doit jamais être commité. Si le fichier a été téléchargé ou copié depuis un autre dossier, supprimer cette copie
en clair.

Pour relire ou modifier plus tard :

```bash
ansible-vault view group_vars/all/vault.yml
ansible-vault edit group_vars/all/vault.yml
```

### Étape 3 : versionner le dossier

Une fois le premier déploiement réussi (partie 3), depuis la racine du dépôt :

```bash
head -1 ansible/group_vars/all/vault.yml
git status
git add ansible
git commit -m "feat(ansible): add the playbook and roles to deploy the stack on the VM"
```

La première commande doit afficher `$ANSIBLE_VAULT;1.1;AES256` : le fichier est chiffré, il peut être versionné. S'il
affiche autre chose, le chiffrer avant (`ansible-vault encrypt group_vars/all/vault.yml`).


## En cas de problème

| Symptôme | Cause | Solution |
|---|---|---|
| `virsh` : `Permission denied` ou `authentication failed` | Les groupes `libvirt` et `kvm` ne sont pas pris en compte | Redémarrer l'ordinateur, puis vérifier avec `id` |
| `terraform` : `No configuration files` | `terraform` est lancé à la main hors de `infra/terraform` | Utiliser `make vm-create`, ou `cd infra/terraform` puis relancer. Supprimer le `terraform.tfstate` éventuellement créé à la racine |
| `apply` : `can't find storage pool 'images'` | Le pool de stockage de libvirt porte un autre nom | `virsh --connect qemu:///system pool-list --all`, puis reporter le nom dans `main.tf` (étape 3 de la partie 1) |
| `apply` : `Could not open ... Permission denied` | AppArmor n'autorise pas les disques de libvirt | Ajouter la règle de l'étape 7, puis `virsh --connect qemu:///system undefine pme-vm` (la VM ratée reste définie), puis relancer `make vm-create` |
| `apply` : `domain 'pme-vm' already exists` | Une VM de ce nom existe déjà dans libvirt : un essai raté, ou une VM créée à la main | `virsh --connect qemu:///system destroy pme-vm`, puis `undefine pme-vm`, puis relancer. Ajouter `--remove-all-storage` seulement pour une VM créée à la main, dont les disques ne sont pas ceux de Terraform |
| `apply` : `couldn't retrieve IP address` ou VM sans adresse | Le disque a déjà démarré avec une autre VM (autre carte réseau) | `make vm-destroy`, puis `make vm-create` : repartir de disques neufs |
| `domifaddr` n'affiche rien | La VM démarre encore, ou l'agent invité n'est pas prêt | Attendre une à deux minutes et relancer |
| `ssh` : `Connection refused` | cloud-init n'a pas fini | Attendre et réessayer |
| `ssh` : `Permission denied (publickey)` | Clé publique mal copiée dans `user-data.yaml` | Corriger le fichier, supprimer la VM (`make vm-destroy`), puis la recréer avec `make vm-create` (étape 8) |
| `ssh` : avertissement `REMOTE HOST IDENTIFICATION HAS CHANGED` | La VM a été recréée avec la même adresse | `ssh-keygen -R ADRESSE_VM`, puis se reconnecter |
| `make vm-tunnel` : le même avertissement, ou la question sur l'empreinte posée à chaque fois | Le tunnel utilise `sudo ssh`, donc la liste des machines connues de `root`, distincte de la tienne | Répondre `yes` à la question (une seule fois par VM). Après une recréation de la VM : `sudo ssh-keygen -R ADRESSE_VM` |
| `ansible-vault` : `Unable to read source file` | La commande est lancée hors du dossier `ansible/` | `cd ansible`, puis relancer |
| Un mot de passe modifié dans le Vault ne change rien sur la VM | Le `.env` est écrit une seule fois et les volumes gardent les anciens comptes | Suivre la procédure « Changer un mot de passe après le premier déploiement » |
| Avertissement de certificat dans le navigateur | Le certificat de la VM n'est pas importé, ou le navigateur n'a pas été redémarré | Importer `~/pme-vm/pme-ca.crt`, puis fermer et rouvrir le navigateur |
| `bind: Address already in use` à l'ouverture du tunnel | Le cluster local occupe les ports 80 et 443 | `make minikube-down` |
| Erreur `502 Bad Gateway` sur tous les sites | Le certificat de Traefik est à renouveler | `make vm-ingress-restart` |
| Erreur `502` après une pause de la VM, `CertificateExpired` dans les journaux, pods en `CrashLoopBackOff` | Certificats du maillage Istio expirés (horloge de la VM en retard) | `make vm-mesh-renew` |

## À compléter

Les sections suivantes seront ajoutées au fur et à mesure :

- sauvegarde du `.env` de la VM (seul élément à conserver après un `minikube delete`) ;
- intégration de la VM et d'Ansible au schéma d'architecture.