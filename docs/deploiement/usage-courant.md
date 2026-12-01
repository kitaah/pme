# Usage courant de la VM

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Les gestes de tous les jours sur la machine virtuelle de déploiement : la démarrer, l'arrêter, y accéder, la mettre à jour, la dépanner |
| **Outil** | Les commandes `make vm-*`, définies à la fin du `Makefile` |
| **Où les lancer** | Sur l'ordinateur, depuis la racine du dépôt |
| **Pré-requis** | La VM est créée et déployée une première fois ([Déploiement sur une VM](vm-ansible.md)) |
| **Liste complète** | `make vm-help`, et la page [Commandes make](../commandes-make.md) |

## Description

Une fois la VM créée et déployée, on ne refait pas ces étapes : on l'**utilise**. Cette page rassemble les situations
qui reviennent, avec pour chacune la commande à lancer. Elle ne remplace pas la page de déploiement, qui décrit la
création de la VM, la préparation d'Ansible et le premier déploiement.

Le principe : **une action courante = une commande `make`**. Les opérations rares et lourdes (créer la VM, la supprimer,
repartir de volumes vides) ne sont volontairement pas des commandes `make` : elles sont décrites pas à pas dans la page de
déploiement, pour qu'on les lance en connaissance de cause.

**Définitions**

| Terme | Définition |
|---|---|
| **VM** | Machine virtuelle : un ordinateur simulé qui tourne dans l'ordinateur réel. Ici, `pme-vm`. |
| **Tunnel SSH** | Connexion qui fait arriver les ports 80 et 443 de l'ordinateur sur ceux de la VM, pour ouvrir le site dans le navigateur. |
| **Pile** | L'ensemble des services de la plateforme (API, modération, interface, Keycloak, PostgreSQL, NATS, Garage, observabilité). |
| **`pme-resume`** | Service installé sur la VM : au démarrage, il relance la pile tout seul. |

## Les commandes

| Commande | Quand l'utiliser |
|---|---|
| **`make vm-start`** | Démarrer la VM. Elle attend que la VM réponde en SSH, puis la pile remonte seule |
| **`make vm-status`** | Voir l'état de la VM, son adresse et les pods de l'application |
| **`make vm-tunnel`** | Ouvrir le site dans le navigateur (laisser le terminal ouvert, `sudo` demandé) |
| **`make vm-stop`** | Arrêter proprement la VM en fin de séance |
| **`make vm-ssh`** | Ouvrir une session sur la VM, pour y lancer des commandes à la main |
| **`make vm-ip`** | Afficher l'adresse de la VM, demandée à libvirt |
| **`make vm-inventaire`** | Écrire cette adresse dans `ansible/inventaire.ini` (fait par `make vm-deploy`) |
| **`make vm-deploy`** | Mettre à jour la plateforme avec Ansible (mot de passe Vault demandé). |
| **`make vm-ingress-restart`** | Corriger un `502 Bad Gateway` partout |
| **`make vm-mesh-renew`** | Corriger un `CertificateExpired` ou des pods en erreur après une pause |
| **`make vm-help`** | Lister ces commandes |

## Scénarios

### Une séance de démonstration

```bash
make minikube-down    # le cluster local libère les ports 80 et 443
make vm-start         # démarre la VM, attend SSH
make vm-status        # les pods repassent en Running en quelques minutes
make vm-tunnel        # laisser ce terminal ouvert, puis ouvrir https://pme.localhost
```

Pour terminer : `Ctrl+C` dans le terminal du tunnel, puis `make vm-stop`.

Le cluster local et la VM ne tournent pas en même temps : ils occupent tous deux les ports 80 et 443 de l'ordinateur.
`make vm-tunnel` refuse de démarrer si ces ports sont déjà pris.

### Après un redémarrage de l'ordinateur

La VM reste arrêtée : lancer `make vm-start`. Le service `pme-resume` relance ensuite la pile seul. Compter quelques
minutes, et suivre avec `make vm-status` jusqu'à ce que tous les pods soient `Running`.

Pour que la VM démarre avec l'ordinateur (facultatif) : `virsh --connect qemu:///system autostart pme-vm`.

### Mettre à jour l'application

Que la modification concerne l'interface, l'API, la modération ou les manifestes Kubernetes, la marche à suivre est la même.
La VM déploie la branche `main` de GitLab (réglage `repo_version`) :

1. Fusionner la modification dans `main` sur GitLab.
2. Lancer `make vm-deploy`.

Ansible récupère le nouveau code, reconstruit les trois images, redéploie, puis redémarre les services si le code a changé.
Les commandes `make seal`, `make image` et `make deploy` sont rejouées à chaque lancement : si rien n'a changé, elles sont
rapides, mais le lancement n'est pas instantané (compter quelques minutes).

Une modification qui n'est pas dans `main` n'est pas déployée : le code de l'ordinateur n'est jamais copié sur la VM, seul
GitLab fait foi.

### Un site en erreur

| Symptôme | Commande | Détail |
|---|---|---|
| `502 Bad Gateway` partout | `make vm-ingress-restart` | Redémarre Traefik, qui reprend un certificat neuf |
| `CertificateExpired`, pods en `CrashLoopBackOff`,<br/>ou site en erreur après une pause de la VM | `make vm-mesh-renew` | Renouvelle les certificats du maillage Istio, puis redémarre Traefik et les applications |

Ces deux commandes s'exécutent sur la VM, par SSH. Le tunnel reste ouvert et le certificat du navigateur ne change pas.

### La VM ne répond plus

```bash
make vm-ip
```

La commande affiche l'adresse que libvirt a donnée à la VM. Les commandes `make vm-*` la demandent elles-mêmes à libvirt : il
n'y a rien à recopier. Seul l'inventaire d'Ansible garde l'adresse dans un fichier, et `make vm-deploy` le régénère à chaque
lancement (`make vm-inventaire` pour le faire seul). Si la VM est arrêtée, les commandes l'indiquent : `make vm-start`.

## Réglages

Les commandes se règlent en ligne de commande, comme les autres cibles du projet : `make vm-start VM_NAME=autre-vm`.

| Variable | Valeur par défaut | Rôle |
|---|---|---|
| **`ADRESSE_VM`** | demandée à libvirt | Adresse de la VM (modifiable à la volée) |
| **`VM_NAME`** | `pme-vm` | Nom de la VM dans libvirt |
| **`VM_USER`** | `deploy` | Utilisateur de connexion |
| **`VM_KEY`** | `~/.ssh/id_ed25519_deploy` | Clé SSH |
| **`VM_CONNECT`** | `qemu:///system` | Connexion libvirt |
| **`VM_REPO`** | `petite-maison-poc` | Dossier du dépôt sur la VM (pas sur l'ordinateur) |

## Pour aller plus loin

- [Déploiement sur une VM](vm-ansible.md) : création de la VM, Ansible, premier déploiement, travail en équipe, changement
  de mot de passe, dépannage
- [Commandes make](../commandes-make.md) : la liste complète des commandes du projet
- [Ansible](../outils/ansible.md) : la fiche de l'outil
