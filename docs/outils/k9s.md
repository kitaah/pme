# k9s

## Fiche d'identité

| Information | Détail |
|---|---|
| **Version** | 0.51.0 sur la VM (`k9s_version` dans `ansible/group_vars/all/vars.yml`) |
| **Rôle** | Interface en terminal pour suivre le cluster : pods, logs, événements, ressources |
| **Catégorie** | Exploitation |
| **Utilisé par** | `make k9s`, `make vm-k9s` |
| **Adresse en local** | Aucune : k9s s'ouvre dans le terminal |
| **Alternative écartée** | Enchaîner des commandes `kubectl` à la main |

## Description

k9s est un outil open source qui affiche l'état d'un cluster Kubernetes dans le terminal, sous forme de tableaux qui se
mettent à jour seuls. Il lit le même fichier de connexion que `kubectl` (`~/.kube/config`) et n'a donc rien à configurer.

**Le problème qu'il résout : observer un cluster demande beaucoup de commandes courtes.**
Pour comprendre pourquoi un pod ne démarre pas, il faut lister les pods, repérer celui qui est en erreur, afficher sa
description, puis lire ses logs. Avec `kubectl`, chaque étape est une commande à retaper, avec le bon nom de pod, copié
depuis l'écran précédent. Pendant un déploiement, on recommence toutes les dix secondes.

**La réponse : un tableau vivant, où l'on navigue au clavier.**
k9s affiche la liste des pods et la rafraîchit en continu. Une touche ouvre les logs du pod sélectionné, une autre sa
description, une autre un terminal dans le conteneur. Les pods en erreur ressortent en couleur : on voit en un coup
d'œil si le démarrage se passe bien.

**Il observe, il ne remplace pas les manifestes.**
Les actions de k9s (supprimer un pod, modifier une ressource) agissent directement sur le cluster, sans passer par les
fichiers de `k8s/`. Le projet s'en sert pour regarder. Ce qui doit durer se change dans les manifestes, puis se
redéploie.

**Définitions**

| Terme | Définition |
|---|---|
| **Kubeconfig** | Fichier `~/.kube/config` qui dit à `kubectl` et à k9s à quel cluster se connecter. |
| **Namespace** | Espace de noms qui regroupe les ressources d'un même ensemble. Celui de l'application s'appelle `pme`. |
| **Pod** | Plus petite unité déployée par Kubernetes : un ou plusieurs conteneurs qui tournent ensemble. |

## Rôle dans le projet

- Il sert à suivre le démarrage de la plateforme, pod par pod, et à lire les logs d'un service sans retaper de commande.
- Il est installé par [Ansible](ansible.md) sur la VM de démonstration, avec le paquet officiel, dans la version fixée par
  `k9s_version`. Sur l'ordinateur, il s'installe à part, selon la
  [procédure officielle](https://k9scli.io/topics/install/).
- Les commandes `make k9s` et `make vm-k9s` l'ouvrent directement sur le namespace de l'application.
- Rien ne dépend de lui : sans k9s, `make pods`, `make logs-api` et `kubectl` donnent les mêmes informations.

!!! note "À savoir"
    k9s regarde le cluster du contexte `kubectl` actif. Sur l'ordinateur, c'est le Minikube local ; pour voir le cluster
    de la VM, il faut lancer `make vm-k9s`, qui l'ouvre sur la VM.

## Fichiers et dossiers principaux

| Fichier ou dossier | Description |
|---|---|
| **`Makefile`** | Les cibles `k9s` et `vm-k9s`. |
| **`ansible/roles/base/tasks/main.yml`** | L'installation de k9s sur la VM, sur le modèle de Minikube. |
| **`ansible/group_vars/all/vars.yml`** | `k9s_version`, la version du paquet installé. |

## Commandes essentielles

| Commande | Description |
|---|---|
| **`make k9s`** | Ouvre k9s sur le namespace de l'application, pour le cluster de l'ordinateur. |
| **`make vm-k9s`** | Ouvre k9s sur la VM, depuis l'ordinateur. |
| **`k9s -n pme`** | Équivalent de `make k9s`, une fois dans la VM (`make vm-ssh`). |

Les touches à connaître, dans k9s :

| Touche | Action |
|---|---|
| **`l`** | Affiche les logs du pod sélectionné. |
| **`d`** | Décrit la ressource sélectionnée : événements, état, raisons d'une erreur. |
| **`s`** | Ouvre un terminal dans le conteneur sélectionné. |
| **`:ns`** | Change de namespace. |
| **`:pods`**, **`:deploy`**, **`:svc`** | Passe à la liste des pods, des déploiements ou des services. |
| **`?`** | Affiche l'aide et toutes les touches. |
| **`q`** ou **`Échap`** | Revient en arrière, puis quitte. |

!!! warning "Attention"
    `ctrl-d` supprime la ressource sélectionnée après confirmation. Un pod supprimé est recréé par son déploiement,
    mais la suppression d'un déploiement ou d'une ressource sans contrôleur est définitive jusqu'au prochain
    `make deploy`.

!!! tip "Astuce"
    `k9s -n pme --readonly` ouvre k9s sans possibilité de modifier ni de supprimer : pratique pour montrer le cluster
    pendant une démonstration, sans risque de fausse manœuvre.

## Pour aller plus loin

- [Site et documentation de k9s](https://k9scli.io/)
- [Installation de k9s](https://k9scli.io/topics/install/)
- [Ansible, qui l'installe sur la VM](ansible.md)
- [Minikube, le cluster qu'il observe](minikube.md)
