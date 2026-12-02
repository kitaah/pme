# Terraform

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Crée la machine virtuelle `pme-vm` (disque, configuration du premier démarrage, mémoire, processeurs, réseau) à partir de fichiers, de façon reproductible |
| **Version** | Terraform 1.6 ou plus, installé depuis le dépôt de HashiCorp. Fournisseur `dmacvicar/libvirt` 0.8.3, fixé par `.terraform.lock.hcl` |
| **Catégorie** | Déploiement (création de l'infrastructure) |
| **Utilisé par** | La commande `terraform`, lancée depuis le dossier `infra/terraform/` |
| **Alternative écartée** | Les commandes manuelles `qemu-img` et `virt-install` |

## Description

Terraform est un outil, édité par HashiCorp, qui crée une infrastructure à partir de fichiers qui la décrivent. On y écrit
ce que l'on veut obtenir (« une machine de 4 processeurs et 8 Go, branchée sur ce réseau »), et l'outil fait ce qu'il
faut pour y arriver.

**Le problème : une machine créée à la main ne se recrée pas à l'identique.**
Créer la VM du projet à la main demande plusieurs commandes dans un ordre précis : préparer le disque à partir de
l'image Ubuntu, écrire le fichier de configuration du premier démarrage, lancer `virt-install` avec une dizaine
d'options. La suppression est tout aussi manuelle. Une option oubliée, et la VM ne ressemble plus à la précédente.

**La réponse : décrire la machine dans des fichiers.**
Les fichiers `.tf` de `infra/terraform/` décrivent chaque élément : le disque, le disque de configuration cloud-init, la
VM. `terraform plan` compare cette description à ce qui existe déjà sur l'ordinateur et montre ce qui va changer.
`terraform apply` le fait. `terraform destroy` supprime tout ce que Terraform a créé. La description est versionnée avec
le code : n'importe quel membre du groupe obtient la même VM.

**Il ne parle pas directement à KVM.**
Terraform passe par un *fournisseur*, un module qui sait dialoguer avec un système précis. Ici, `dmacvicar/libvirt`
transmet les demandes à libvirt, le service qui gère les machines virtuelles de l'ordinateur.

**Où il s'arrête.**
Terraform crée la machine, puis son travail est terminé : dès que la VM répond en SSH, c'est Ansible qui la configure et
y déploie la plateforme. En production, le même outil servirait aussi à créer le cluster Kubernetes managé et le stockage ;
cette démonstration ne l'utilise que pour la VM locale.

```d2
vars: {
  d2-config: {
    layout-engine: elk
    theme-id: 5
    pad: 8
  }
}
direction: right

classes: {
  boite: {
    style: {
      font-size: 24
      border-radius: 12
    }
  }
}

fichiers: "Fichiers .tf\ninfra/terraform/" {class: boite}
terraform: "terraform apply" {class: boite}
libvirt: "libvirt\nKVM" {class: boite}
vm: "VM pme-vm" {class: boite}

fichiers -> terraform
terraform -> libvirt
libvirt -> vm
```

**Définitions**

| Terme | Définition |
|---|---|
| **apply** | Commande qui crée ou modifie l'infrastructure pour qu'elle corresponde à la description. |
| **Fichier d'état** | Fichier (`terraform.tfstate`) où Terraform note ce qu'il a créé. Il est propre à l'ordinateur et n'est jamais versionné. |
| **Fournisseur (provider)** | Module qui permet à Terraform de dialoguer avec un système précis. Ici, `dmacvicar/libvirt`. |
| **Fichier de verrouillage** | Fichier (`.terraform.lock.hcl`) qui fixe la version exacte du fournisseur. Il est versionné. |
| **plan** | Commande qui montre ce qui serait créé, modifié ou supprimé, sans rien faire. |
| **Pool de stockage** | Dossier géré par libvirt, où il range les disques des machines virtuelles. |
| **Ressource** | Un élément décrit dans un fichier `.tf` : un disque, un disque cloud-init, une machine virtuelle. |

## Rôle dans le projet

- Il crée la VM `pme-vm` sur laquelle Ansible déploie la plateforme : un disque de 40 Go maximum construit à partir de
  l'image Ubuntu 24.04, 4 processeurs, 8 Go de mémoire, le réseau NAT `default` de libvirt.
- Il réutilise tel quel le fichier `ansible/vm/user-data.yaml` : le compte `deploy` et la clé SSH y sont déjà décrits.
- Il permet de supprimer et de recréer la VM en deux commandes (`make vm-destroy`, `make vm-create`), ce qui rend la
  machine jetable.
- Il ne remplace ni Ansible, ni les commandes `make vm-*`, qui fonctionnent comme avant. Sans lui, la VM se crée à la
  main, avec `qemu-img` et `virt-install`.

!!! note "À savoir"
    Les trois ressources sont : le disque de la VM (qui s'appuie sur l'image Ubuntu déjà présente dans le pool de
    libvirt), le disque cloud-init (qui contient `user-data.yaml`) et la VM elle-même. L'adresse de la VM est affichée à
    la fin de `terraform apply` (`vm_ip`), mais les commandes `make vm-*` la demandent à libvirt, comme avant.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`infra/terraform/main.tf`** | La description de la VM : fournisseur, disque, disque cloud-init, machine virtuelle. |
| **`infra/terraform/variables.tf`** | Les réglages : nom de la VM, processeurs, mémoire, taille du disque. |
| **`infra/terraform/outputs.tf`** | Ce que Terraform affiche à la fin : l'adresse de la VM. |
| **`infra/terraform/.terraform.lock.hcl`** | La version exacte du fournisseur libvirt. Versionné. |
| **`infra/terraform/.gitignore`** | Exclut l'état (`*.tfstate`), le dossier `.terraform/` et les fichiers de variables locaux. |
| **`infra/terraform/terraform.tfstate`** | Le registre de ce que Terraform a créé. Propre à l'ordinateur, **jamais versionné**, à ne pas supprimer. |
| **`ansible/vm/user-data.yaml`** | La configuration du premier démarrage, lue par Terraform. |

## Commandes essentielles

Les deux commandes `make` suffisent au quotidien. Elles lancent Terraform dans `infra/terraform/`, d'où qu'on les lance.

| Commande | Description |
|---|---|
| **`make vm-create`** | Crée la VM : `terraform init`, puis `terraform apply`. Le plan est affiché, `yes` à confirmer. |
| **`make vm-destroy`** | Supprime la VM et ses disques (`terraform destroy`). Confirmation demandée. |

Pour utiliser Terraform directement, se placer dans le dossier `infra/terraform/` :

| Commande | Description |
|---|---|
| **`terraform init`** | Télécharge le fournisseur libvirt. À faire une fois. |
| **`terraform fmt`**<br>**`terraform validate`** | Met les fichiers en forme, puis vérifie qu'ils sont valides. |
| **`terraform plan`** | Montre ce qui serait créé, modifié ou supprimé, sans rien faire. |
| **`terraform apply`** | Crée la VM, après confirmation. |
| **`terraform output vm_ip`** | Affiche l'adresse de la VM. |
| **`terraform destroy`** | Supprime la VM et ses disques. L'image Ubuntu de base est conservée. |

!!! warning "Attention"
    `terraform destroy` supprime la VM **avec tout son contenu** : cluster, données et comptes. Après un `apply`, il faut
    relancer `make vm-deploy`. De même, si un `plan` annonce `must be replaced`, la VM sera détruite puis recréée : ne
    valider qu'en connaissance de cause. Ne jamais supprimer `terraform.tfstate`, ni lancer `terraform` à la main hors du
    dossier `infra/terraform/` (`make vm-create` s'en charge).

!!! tip "Astuce"
    Lancer `terraform plan` avant chaque `terraform apply` : il montre ce qui va se passer. Un plan qui annonce `0 to add,
    0 to change, 0 to destroy` signifie que la VM est déjà conforme à sa description.

## Pour aller plus loin

- [Documentation de Terraform](https://developer.hashicorp.com/terraform)
- [Fournisseur libvirt pour Terraform](https://github.com/dmacvicar/terraform-provider-libvirt)
- [Déploiement sur une VM avec Terraform et Ansible](../deploiement/vm-ansible.md), la procédure complète du projet
- [Ansible](ansible.md), l'outil qui configure la VM que Terraform crée
