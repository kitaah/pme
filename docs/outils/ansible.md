# Ansible

!!! note "Sans Terraform"
    Pour une VM créée à la main avec `virt-install`, voir la fiche [Ansible (sans Terraform)](ansible-sans-terraform.md).

## Fiche d'identité

| Information | Détail |
|---|---|
| **Version** | ansible-core 2.21, installé avec le paquet `ansible` 14 (par `pipx`) |
| **Rôle** | Déploie la plateforme complète sur une machine virtuelle, de façon reproductible, depuis l'ordinateur |
| **Catégorie** | Déploiement |
| **Utilisé par** | `ansible-playbook` et `ansible-vault`, lancés depuis le dossier `ansible/` |
| **Alternative écartée** | Un job de déploiement dans la pipeline GitLab, ou un script shell à rejouer à la main |

## Description

Ansible est un outil open source qui configure des machines à distance, par SSH, à partir de fichiers YAML. On y décrit
l'état voulu d'une machine (« Docker est installé », « ce fichier existe avec ce contenu »), et l'outil fait ce qu'il
faut pour y arriver.

**Le problème : un déploiement fait à la main ne se reproduit pas.**
Installer Docker, Minikube et leurs outils, écrire le fichier des secrets, construire les images, lancer le
déploiement : ce sont une vingtaine d'actions, dans un ordre précis, avec des versions précises. Une étape oubliée ou
faite dans le désordre donne une machine qui ne ressemble pas à la précédente, et personne ne sait dire pourquoi.

**La réponse : décrire le déploiement dans des fichiers.**
Un *playbook* liste les étapes, regroupées en *rôles*. Ansible les exécute dans l'ordre sur la machine cible et ne refait
pas ce qui est déjà fait : lancé une deuxième fois, il ne change que ce qui diffère. Le déploiement devient un
programme versionné avec le code, que n'importe quel membre du groupe peut rejouer sur une machine neuve.

**Aucun logiciel à installer sur la machine cible.**
Ansible se connecte en SSH et lance de petits programmes Python déjà présents sur Ubuntu. Seul l'ordinateur qui pilote a
besoin d'Ansible. La machine cible n'en garde aucune trace, hors des fichiers et des services qu'il y a créés.

**Pourquoi pas la pipeline GitLab.**
La VM tourne sur l'ordinateur, derrière un réseau privé : les machines qui exécutent la pipeline (les *runners*) ne
peuvent pas la joindre. Le déploiement se lance donc depuis l'ordinateur. La pipeline garantit la qualité du code ;
Ansible garantit que le déploiement se rejoue à l'identique.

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

ordinateur: "Ordinateur\nansible-playbook" {class: boite}
vm: "VM pme-vm\nrôles base, application,\nverification" {class: boite}
cluster: "Cluster Minikube\napplication déployée" {class: boite}

ordinateur -> vm: "SSH"
vm -> cluster: "make deploy"
```

**Définitions**

| Terme | Définition |
|---|---|
| **Ansible Vault** | Commande qui chiffre un fichier de secrets avec un mot de passe. Le fichier chiffré se versionne sans risque. |
| **Idempotent** | Se dit d'une tâche qu'on peut rejouer sans effet de bord : une fois l'état voulu atteint, elle ne change plus rien. |
| **Inventaire** | Fichier qui liste les machines à configurer et leur adresse (`inventaire.ini`). |
| **Playbook** | Fichier YAML qui décrit, dans l'ordre, ce qu'Ansible doit faire sur les machines (`playbook.yml`). |
| **Rôle** | Dossier qui regroupe les tâches d'un même thème : `base`, `application`, `verification`. |
| **Tâche** | Une action décrite en YAML : installer un paquet, écrire un fichier, lancer une commande. |
| **Variable** | Valeur réutilisable dans les tâches. Celles du projet sont dans `group_vars/all/`. |

## Rôle dans le projet

- Il prend le relais de Terraform, qui a créé la VM (voir [Terraform](terraform.md)).
- Il crée sur la VM tout ce que le projet exige : Docker avec buildx, kubectl, Minikube, k9s, k6, Helm, le pare-feu qui ne laisse
  entrer que SSH.
- Il récupère le code depuis GitLab avec un jeton de déploiement en lecture seule, écrit le `.env` depuis le Vault, puis
  enchaîne les mêmes cibles `make` que sur l'ordinateur : `minikube-up`, `kubeseal`, `seal`, `image`, `deploy`.
- Il installe un service systemd qui relance la pile (`make resume`) quand la VM redémarre.
- Il vérifie le résultat (`make smoke`) et rapatrie sur l'ordinateur le certificat de la VM et le `.env`, hors du dépôt.
- Sans lui, le déploiement sur la VM redevient une suite de commandes manuelles, sans garantie de résultat identique.

!!! note "À savoir"
    Le `.env` de la VM n'est écrit qu'une seule fois. Les mots de passe des bases sont fixés à la création des volumes :
    réécrire le fichier à chaque lancement casserait les services. Pour changer un mot de passe après le premier
    déploiement, voir la page [Déploiement sur une VM](../deploiement/vm-ansible.md).

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`ansible/ansible.cfg`** | Réglages par défaut : inventaire, utilisateur SSH, clé, connexion maintenue pendant les longues tâches. |
| **`ansible/inventaire.ini`** | Adresse de la VM. Fichier généré par `make vm-inventaire` à partir de libvirt, non versionné. |
| **`ansible/playbook.yml`** | L'ordre d'exécution : `base`, puis `application`, puis `verification`. |
| **`ansible/group_vars/all/vars.yml`** | Les réglages du déploiement : dépôt cloné, versions, ressources du cluster. |
| **`ansible/group_vars/all/vault.yml`** | Les secrets, chiffrés avec Ansible Vault. |
| **`ansible/vault.exemple.yml`** | Le modèle du fichier de secrets, sans valeur réelle. Inutile pour ce projet (le fichier chiffré est dans le dépôt) : il sert à reproduire la mise en place dans un autre projet. |
| **`ansible/roles/base/`**<br>**`ansible/roles/application/`**<br>**`ansible/roles/verification/`** | Les tâches de chaque rôle ; `application` contient aussi les modèles du `.env` et du service de relance. |
| **`ansible/vm/user-data.yaml`** | La configuration cloud-init de la VM : utilisateur, clé SSH, paquets. Lu par Terraform à la création de la VM, pas par Ansible. |

## Commandes essentielles

À lancer depuis le dossier `ansible/` de l'ordinateur.

| Commande | Description |
|---|---|
| **`ansible all -m ping`**<br>**`--ask-vault-pass`** | Vérifie qu'Ansible joint la VM et déchiffre le Vault. |
| **`ansible-playbook playbook.yml`**<br>**`--ask-vault-pass`** | Déploie la plateforme sur la VM. Rejouable à volonté. |
| **`make vm-deploy`** | Raccourci de la commande précédente, lancé depuis la racine du dépôt. Il régénère d'abord l'inventaire (`make vm-inventaire`). Voir aussi `make vm-help`. |
| **`ansible-vault encrypt`**<br>**`group_vars/all/vault.yml`** | Chiffre le fichier de secrets. |
| **`ansible-vault view`**<br>**`group_vars/all/vault.yml`** | Affiche le contenu déchiffré. |
| **`ansible-vault edit`**<br>**`group_vars/all/vault.yml`** | Modifie le contenu, puis rechiffre. |
| **`ansible-vault rekey`**<br>**`group_vars/all/vault.yml`** | Change le mot de passe du Vault sans toucher au contenu. |

!!! warning "Attention"
    Ne jamais commiter `vault.yml` en clair. Avant chaque commit, vérifier que sa première ligne est
    `$ANSIBLE_VAULT;1.1;AES256`. Le fichier chiffré reste dans l'historique Git : si le mot de passe Vault fuit, il
    faut aussi changer les secrets eux-mêmes.

!!! tip "Astuce"
    Pour lancer une commande sur la VM sans s'y connecter, la passer entre apostrophes à la suite de `ssh`, par exemple
    `ssh -i ~/.ssh/id_ed25519_deploy deploy@ADRESSE_VM 'kubectl -n pme get pods'`. Le résultat s'affiche et la main est
    rendue.

## Pour aller plus loin

- [Documentation d'Ansible](https://docs.ansible.com/)
- [Ansible Vault](https://docs.ansible.com/ansible/latest/vault_guide/index.html)
- [Déploiement sur une VM avec Terraform et Ansible](../deploiement/vm-ansible.md), la procédure complète du projet
- [Terraform](terraform.md), l'outil qui crée la VM sur laquelle Ansible travaille
- [Usage courant de la VM](../deploiement/usage-courant.md), les commandes `make vm-*` au quotidien
- [Minikube](minikube.md), le cluster que le playbook crée sur la VM
