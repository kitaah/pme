# Lancer le test de montée en charge

## Fiche d'identité

| Information | Détail |
|---|---|
| **Rôle** | Vérifier que, sous charge, le cluster ajoute des pods à l'API et recrée un pod perdu, sans dépasser 1 % d'erreurs |
| **Cluster visé** | Le Minikube de la VM `pme-vm` |
| **Deux façons de le lancer** | **A.** À la main, depuis l'ordinateur : `make vm-charge`<br>**B.** Depuis la pipeline GitLab : job manuel `test:performance:scale` |
| **Durée** | Environ 2 minutes 30 de test, plus 1 à 2 minutes de préparation |
| **Résultats** | Le dossier `scaling-results/` : `summary.json`, `hpa.log`, `k6.log` et `version.txt` (version testée) |
| **Pré-requis commun** | La VM est créée et déployée une première fois ([Déploiement sur une VM](vm-ansible.md)) |

## Description

Le job `test:performance` de la pipeline mesure la rapidité de l'API, mais sur un seul processus, sans Kubernetes : il ne
montre ni l'ajout de pods, ni la perte d'un pod. Le **test de montée en charge** complète ce contrôle sur le cluster de la
VM, là où l'application tourne vraiment. Son déroulé complet est décrit dans la page
[Tests de performance](../pipeline/tests-performance.md#test-de-montee-en-charge-make-charge-et-make-vm-charge).

**Pourquoi deux façons de le lancer ?**
Les deux lancent exactement le même script, `scripts/scaling-test.sh`, sur la VM. Seul change celui qui donne l'ordre :

| | **A. `make vm-charge`** | **B. Job manuel de la pipeline** |
|---|---|---|
| **Qui donne l'ordre** | Un terminal de l'ordinateur | Un clic sur ▶ dans GitLab |
| **Mise en place** | Aucune, en dehors de la VM | Une fois : deux variables GitLab |
| **Où voir le déroulé** | Dans le terminal, en direct | Dans le log du job |
| **Résultats** | Sur la VM (à copier si besoin) | Téléchargeables depuis le job pendant une semaine |
| **Quand le choisir** | Pour essayer, régler ou répéter une démonstration | Pour garder une trace datée, rattachée à un commit |

!!! note "À savoir"
    En entreprise, la façon de référence est la B : un job de pipeline sur la recette, planifié (chaque nuit ou chaque
    semaine) et lancé à la demande avant une mise en production. Dans ce projet, le job est seulement manuel, parce que
    la VM n'est pas allumée en permanence. La façon A sert à mettre au point ou à répéter la démonstration.

**Ce que fait le test, en bref.**
Le script lève temporairement les limites de débit, obtient un vrai jeton de membre, puis k6 simule 40 utilisateurs. Il
vérifie que l'autoscaler ajoute des pods à l'API, supprime un pod en pleine charge et contrôle qu'il est recréé. À la fin,
même en cas d'échec, il supprime le membre de test et rétablit les limites de débit.

**Définitions**

| Terme | Définition |
|---|---|
| **Autoscaler (HPA)** | Ressource Kubernetes qui ajuste le nombre de pods selon la charge mesurée. Ici : 2 pods au minimum, 4 au maximum, seuil de 70 % du processeur. |
| **Job manuel** | Job de pipeline qui ne se lance que sur un clic. Il ne bloque ni la pipeline ni la release. |
| **k6** | Outil open source qui simule des utilisateurs virtuels et mesure les temps de réponse. Il est installé dans la VM par Ansible. |
| **Variable protégée** | Variable GitLab transmise uniquement aux pipelines des branches protégées, ici `main`. |
| **Variable de type File** | Variable GitLab dont la valeur est écrite dans un fichier temporaire par le runner. Sert à passer une clé SSH. |

## Avant de commencer (les deux façons)

Le test s'exécute avec **le dépôt qui se trouve sur la VM**, pas avec celui de l'ordinateur. Il faut donc une VM allumée,
une pile prête et un dépôt à jour.

1. Démarrer la VM, puis attendre que tous les pods soient `Running` et prêts :

    ```bash
    make vm-start
    make vm-status
    ```

2. Envoyer les modifications sur GitLab, puis les déployer sur la VM. Cette étape n'est utile que si le code, le
   `Makefile` ou le script du test ont changé depuis le dernier déploiement :

    ```bash
    git push
    make vm-deploy
    ```

!!! note "À savoir"
    Aucun tunnel n'est nécessaire : k6 tourne dans la VM et vise le cluster de la VM. Il n'est pas utile d'ouvrir
    `make vm-tunnel`, ni d'arrêter le cluster local.

!!! note "À savoir"
    Un changement qui ne concerne que `.gitlab-ci.yml` n'exige pas `make vm-deploy` : la VM n'utilise pas ce fichier. En
    revanche, `git push` reste indispensable pour que GitLab le voie.

## Façon A : depuis l'ordinateur, avec `make vm-charge`

C'est la façon la plus simple : aucune configuration, une seule commande.

1. Dans un deuxième terminal, suivre l'autoscaler en direct (`Ctrl+C` pour quitter) :

    ```bash
    make vm-hpa
    ```

2. Facultatif, dans un troisième terminal, voir les pods apparaître et le pod supprimé être recréé (`q` pour quitter) :

    ```bash
    make vm-k9s
    ```

3. Dans le premier terminal, lancer le test :

    ```bash
    make vm-charge
    ```

    Si l'autoscaler n'ajoute aucun pod, relancer avec plus d'utilisateurs :

    ```bash
    make vm-charge VUS=60
    ```

4. Lire la version testée, affichée en premier, puis le bilan affiché en fin de test : nombre de pods au départ et au plus fort de la charge, p95 du dépôt et de la
   consultation, taux d'erreurs, pod supprimé recréé. La dernière ligne doit indiquer `OK  montee en charge et
   disponibilite demontrees`.

**Variante : lancer la commande dans la VM.** Le résultat est identique ; on ouvre une session sur la VM, puis on lance
le test à partir de son dépôt :

```bash
make vm-ssh
cd petite-maison-poc
make charge
```

**Récupérer les résultats sur l'ordinateur.** Ils sont écrits dans `scaling-results/`, **sur la VM**. Pour les copier
dans le dossier courant de l'ordinateur :

```bash
scp -i ~/.ssh/id_ed25519_deploy -r deploy@$(make -s vm-ip):petite-maison-poc/scaling-results .
```

## Façon B : depuis la pipeline, avec le job manuel

Le job `test:performance:scale` se connecte à la VM en SSH et y lance `make charge`. Il apparaît dans le stage
`performance` de chaque pipeline de la branche `main`, mais il ne démarre que sur un clic.

### Mise en place, une seule fois

1. **Le runner doit être celui de l'ordinateur.** La VM est sur un réseau privé de l'ordinateur : les runners partagés de
   GitLab ne peuvent pas l'atteindre. Voir [Runner GitLab auto-hébergé](../pipeline/runner-auto-heberge.md). Pour
   vérifier que les conteneurs du runner voient la VM :

    ```bash
    docker run --rm alpine ping -c 2 $(make -s vm-ip)
    ```

    Le résultat attendu est `0% packet loss`.

2. **Vérifier que `main` est une branche protégée** : *Settings > Repository > Protected branches*. C'est le cas par
   défaut. Sans cela, les variables protégées ne sont pas transmises au job.

3. **Créer les deux variables** dans *Settings > CI/CD > Variables > Add variable* :

    | Réglage | `VM_HOST` | `VM_SSH_KEY` |
    |---|---|---|
    | **Rôle** | Adresse de la VM | Clé privée SSH de l'utilisateur `deploy` |
    | **Type** | Variable | File |
    | **Valeur** | Le résultat de `make vm-ip` (par exemple `192.168.122.235`) | Le résultat de `cat ~/.ssh/id_ed25519_deploy`, en entier, lignes `BEGIN` et `END` comprises |
    | **Protect variable** | Coché | Coché |
    | **Visibility** | Visible | Visible (pas « Masked ») |

    Pour afficher la clé à copier :

    ```bash
    cat ~/.ssh/id_ed25519_deploy
    ```

4. **Le job est déjà défini** dans [`.gitlab-ci.yml`](https://gitlab.com/kitaah/pme/-/blob/main/.gitlab-ci.yml) :
   il n'y a rien à ajouter.

!!! warning "Attention"
    GitLab refuse de **masquer** une valeur sur plusieurs lignes : une clé privée ne peut donc pas être en « Masked ».
    Elle reste protégée par le réglage *Protect variable* et par le fait que les logs du job n'affichent jamais son
    contenu. Ne jamais l'afficher dans un job (`cat`, `echo`).

!!! tip "Astuce"
    En entreprise, on crée une clé réservée à la pipeline, distincte de celle des personnes, pour pouvoir la révoquer sans
    toucher aux accès de l'équipe. Ici, la clé de l'utilisateur `deploy` sert aux deux : c'est un environnement de
    démonstration.

### À chaque lancement

1. Démarrer la VM et vérifier la pile, puis déployer si besoin (voir « Avant de commencer »).
2. Dans GitLab, ouvrir *Build > Pipelines*, puis la dernière pipeline de `main`.
3. Dans la colonne `performance`, cliquer sur le nom du job `test:performance:scale`. La page du job propose un champ
   *Variables* : pour changer le nombre d'utilisateurs, saisir la clé `VUS` et la valeur voulue (par exemple `60`).
   Sans rien saisir, le test utilise 40 utilisateurs. Cliquer ensuite sur *Run job* (ou directement sur ▶ depuis la
   pipeline).
4. Suivre le log du job. Sa première ligne utile indique la version testée : un avertissement apparaît si ce n'est pas
   celle du commit de la pipeline. En parallèle, `make vm-hpa` montre l'autoscaler en direct.
5. Lire le bilan en fin de log, puis télécharger les résultats depuis le panneau de droite : *Job artifacts > Download*.
   Ils sont conservés une semaine.

!!! note "À savoir"
    Le bouton ▶ n'existe que dans les pipelines créées **après** l'ajout du job. Après le premier `git push`, attendre la
    nouvelle pipeline, ou la relancer.

!!! note "À savoir"
    Le job est « autorisé à échouer » : s'il échoue, la pipeline passe en orange (avertissement), mais la release n'est
    pas bloquée. Un échec est une mesure, pas une panne : le job n'est jamais relancé automatiquement.

!!! note "À savoir"
    Un seul test tourne à la fois. Dans GitLab, un second lancement du job attend la fin du premier
    (`resource_group`). Sur la VM, un verrou refuse aussi un `make vm-charge` lancé pendant le job, et inversement :
    deux tests simultanés se gêneraient (limites de débit, pod supprimé, compte de test).

!!! warning "Attention"
    Ne pas annuler le job en cours de route. Pendant le test, les limites de débit sont levées ; le script les rétablit à
    la fin, même en cas d'échec, mais pas si le job est coupé net. Dans ce cas, rejouer `make vm-deploy` remet les valeurs
    des manifestes.

## Dépannage

| Symptôme | Cause probable et action |
|---|---|
| **`VM_HOST est vide`** | La variable n'existe pas, ou elle est protégée et la branche ne l'est pas. Vérifier la variable et la protection de `main`. |
| **`Load key ... error in libcrypto`** | La clé de `VM_SSH_KEY` est incomplète ou abîmée par le copier-coller. La recopier en entier. Contrôler la clé avec `ssh-keygen -y -f ~/.ssh/id_ed25519_deploy` : elle doit afficher une clé publique sans demander de mot de passe. |
| **`Permission denied (publickey)`** | La clé publique n'est pas autorisée sur la VM, par exemple après la recréation de la VM. Vérifier que `make vm-ssh` fonctionne depuis l'ordinateur. |
| **`Connection timed out` ou `No route to host`** | La VM est arrêtée (`make vm-start`), son adresse a changé (`make vm-ip`, puis mettre à jour `VM_HOST`), ou le job s'exécute sur un runner partagé et non sur celui de l'ordinateur. |
| **Le job reste en attente (« pending » ou « stuck »)** | Le runner de l'ordinateur est arrêté. Le démarrer (voir [Runner GitLab auto-hébergé](../pipeline/runner-auto-heberge.md)). |
| **`make: *** No rule to make target 'charge'`** | Le dépôt de la VM est trop ancien. Faire `git push`, puis `make vm-deploy`. |
| **`metrics-server ne repond pas` ou `Application injoignable`** | La pile démarre encore. Attendre que `make vm-status` montre tous les pods `Running`, puis relancer. |
| **`KO  l'autoscaler n'a pas ajoute de pod`** | La charge est insuffisante pour la machine. Relancer avec `make vm-charge VUS=60` (façon A), ou avec la variable `VUS` à 60 (façon B). |
| **`la version testee n'est pas celle du commit de la pipeline`** | La VM n'a pas le dernier code. Si le code, le `Makefile` ou le script ont changé : `git push`, `make vm-deploy`, puis relancer. Un commit de documentation seul ne change pas le résultat. |
| **`Un test de montee en charge est deja en cours sur ce cluster`** | Un autre test tourne (job ou `make vm-charge`). Attendre sa fin, puis relancer. |

## Pour aller plus loin

- [Tests de performance](../pipeline/tests-performance.md) : le déroulé du test, ses seuils et le job `test:performance`
- [Usage courant de la VM](usage-courant.md) : démarrer, arrêter, mettre à jour et dépanner la VM
- [Runner GitLab auto-hébergé](../pipeline/runner-auto-heberge.md) : le runner qui atteint la VM
- [k6](../outils/k6.md) : la fiche de l'outil de charge
