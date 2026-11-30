# pizza-del-esgi-infrastructure — Groupe 5

**Pizza del ESGI** est une pizzeria fictive qui publie la carte de ses pizzas sur une page web. La page est servie par nginx sur au moins deux instances derrière un Application Load Balancer, dans deux environnements identiques, **dev** et **prod**, sur AWS (Learner Lab, `us-east-1`). Tout est décrit en Terraform et déployé par GitHub Actions.

| Document | Contenu |
|---|---|
| [ARCHITECTURE.md](ARCHITECTURE.md) | Schéma, décisions, alternatives écartées, extension |
| [SECURITE.md](SECURITE.md) | Secret, scan checkov, politique IAM idéale, écart avec OIDC |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Règles d'équipe (branches, PR, relecture, versions du module) |
| [CADRAGE.md](CADRAGE.md) | Équipe, rôles, répartition |
| [RESTE_A_FAIRE.md](RESTE_A_FAIRE.md) | Derniers items avant le gel |

## Arborescence

```text
.
├── envs/
│   ├── dev/                 un dossier = un environnement = un state
│   │   ├── backend.tf       state S3 : pizza-del-esgi/dev/terraform.tfstate
│   │   ├── versions.tf      Terraform, provider AWS, tags par défaut
│   │   ├── variables.tf     owner, environment, db_password, instance_type
│   │   ├── network.tf       VPC du registre (2 zones, subnets publics, sans NAT)
│   │   ├── secrets.tf       /pizza-del-esgi/dev/db_password (SecureString, value_wo)
│   │   ├── main.tf          AMI Debian 12 + appel du module « pile web » par tag
│   │   ├── outputs.tf       alb_dns_name, asg_name, target_group_arn...
│   │   └── terraform.tfvars.example
│   └── prod/                identique, clé de state pizza-del-esgi/prod/...
├── scripts/
│   ├── creer-bucket-state.sh     crée le bucket de state (versionné, chiffré, privé)
│   ├── supprimer-bucket-state.sh supprime le bucket, en tout dernier
│   ├── ci-secrets.sh             recopie les identifiants du lab dans les secrets GitHub
│   └── admin-ssm.sh              extension : administration nginx sans SSH
├── .github/workflows/
│   ├── terraform-pr.yml     sur chaque PR : fmt, validate, plan dev + prod en commentaire, checkov
│   └── terraform-apply.yml  au merge : apply dev, puis prod après approbation ; job de dérive
└── ci_oidc_compte_classique.tf.exemple   OIDC pour un compte AWS classique (non appliqué)
```

Le module « pile web » (SG, Launch Template, ALB, target group, listener, ASG, `bootstrap.sh`) vit dans son propre dépôt, [`terraform-aws-pizza-del-esgi`](https://github.com/mateoBG77/terraform-aws-pizza-del-esgi), appelé par tag (`?ref=v1.0.3`).

## Prérequis

| Outil | Version | Vérifier |
|---|---|---|
| Terraform | 1.14 ou plus (CI : 1.17.1) | `terraform version` |
| AWS CLI | v2 | `aws --version` |
| Git et GitHub CLI | `gh` connecté au compte GitHub | `gh auth status` |
| Learner Lab AWS Academy | session démarrée (pastille verte) | `aws sts get-caller-identity` |

## Identifiants

Rien n'est jamais écrit dans un fichier du dépôt : `*.tfvars`, `*.tfstate`, `*.pem` et `.env` sont dans `.gitignore`.

- **Poste** : Learner Lab → *Start Lab* → *AWS Details* → *AWS CLI : Show*, coller le bloc dans `$HOME/.aws/credentials`. Ces identifiants expirent au bout de 4 h.
- **CI** : secrets du dépôt `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`, recopiés par le référent avec `./scripts/ci-secrets.sh` **à chaque Start Lab** ; `DB_PASSWORD_DEV` et `DB_PASSWORD_PROD` ; variable `OWNER` (trigramme du référent).

## Mise en place (une seule fois, par le référent AWS)

```bash
./scripts/creer-bucket-state.sh pizza-del-esgi-tfstate-<trigramme>
./scripts/ci-secrets.sh
openssl rand -base64 24 | gh secret set DB_PASSWORD_DEV
openssl rand -base64 24 | gh secret set DB_PASSWORD_PROD
gh variable set OWNER --body "<trigramme>"
```

- Si le trigramme n'est pas `mca`, remplacer le nom du bucket dans `envs/dev/backend.tf` et `envs/prod/backend.tf`.
- Les mots de passe sont générés et envoyés directement à GitHub : ils ne s'affichent jamais.
- Réglages GitHub : `main` protégée (PR, une approbation, statuts `plan (dev)` et `plan (prod)` requis, branche à jour) ; environnement `prod` avec relecteurs obligatoires.

## Déploiement

Les environnements `envs/dev` et `envs/prod` utilisent le même module
web, appelé par un tag de version. Leurs states sont séparés dans
le bucket S3 `pizza-del-esgi-tfstate-mca`, en région `us-east-1`.

Le bucket de state doit exister avant le premier `terraform init`.
Sa création à la CLI est prise en charge par le référent AWS.

### Déploiement par GitHub Actions

1. Créer une branche et proposer les modifications dans une pull request.
2. Vérifier les résultats de `fmt`, `validate` et `plan` pour dev et prod.
3. Faire relire et approuver la pull request par un autre membre.
4. Fusionner dans `main` : le workflow `terraform-apply` déploie dev.
5. Faire approuver le déploiement de prod dans GitHub Actions.

Les identifiants temporaires du Learner Lab sont renouvelés par le
référent AWS dans les secrets GitHub lorsqu'ils expirent.

### Exécution locale

Prérequis : Terraform >= 1.14, AWS CLI et une session AWS valide.
Vérifier le compte utilisé avant toute opération :

```bash
aws sts get-caller-identity
```

Les opérations sur l'infrastructure partagée se font en coordination
avec le référent AWS, sans exécution simultanée avec la CI.

Depuis la racine du dépôt, préparer les variables non sensibles :

```bash
cp envs/dev/terraform.tfvars.example envs/dev/terraform.tfvars
```

Vérifier les valeurs du fichier. Fournir le mot de passe par une
variable d'environnement, sans l'enregistrer dans le dépôt :

```bash
read -s -p "Mot de passe SSM (16 caractères minimum) : " TF_VAR_db_password
echo
export TF_VAR_db_password
```

Initialiser, vérifier le plan puis appliquer les changements :

```bash
terraform -chdir=envs/dev init
terraform -chdir=envs/dev validate
terraform -chdir=envs/dev plan
terraform -chdir=envs/dev apply
```

Pour prod, utiliser son propre fichier de variables et remplacer
`envs/dev` par `envs/prod`.

## Vérification

### Page web

Après un apply réussi, récupérer le nom DNS de l'ALB :

```bash
terraform -chdir=envs/dev output -raw alb_dns_name
```

Tester l'adresse obtenue :

```bash
curl --fail --max-time 20 "http://<alb_dns_name>"
```

Remplacer `<alb_dns_name>` par la sortie Terraform.

La page doit afficher le menu, l'environnement, l'identifiant de
l'instance qui répond et « Secret charge : oui ».
La valeur du secret ne doit jamais apparaître.

Une page qui répond avec « Secret charge : non » ne valide pas
la lecture du secret.

Vérifier également dans AWS que les deux instances de l'ASG sont
`InService` et que les cibles du target group sont `healthy`.

### Administration sans SSH

Depuis un poste connecté au compte AWS hébergeant les instances,
récupérer le nom de l'ASG :

```bash
terraform -chdir=envs/dev output -raw asg_name
```

Lancer ensuite :

```bash
./scripts/admin-ssm.sh "<asg_name>" us-east-1
```

Le script vérifie la configuration Nginx, recharge le service et
contrôle son état sur les instances de l'ASG via SSM Run Command.

Chaque instance ciblée doit retourner un statut `Success`.
L'agent SSM doit être démarré et les instances doivent être
enregistrées dans Systems Manager. Aucune connexion SSH ni paire
de clés n'est nécessaire.

## Destruction

La destruction de l'infrastructure partagée est coordonnée avec
le référent AWS. Vérifier le compte actif et l'absence de
déploiement CI en cours.

Avec les variables requises et une session AWS valide, détruire
prod puis dev :

```bash
terraform -chdir=envs/prod init
terraform -chdir=envs/prod destroy
terraform -chdir=envs/dev init
terraform -chdir=envs/dev destroy
```

Examiner chaque plan de destruction avant de confirmer.
Les paramètres SSM propres aux environnements sont également supprimés.

Conserver le bucket de state jusqu'à la fin des vérifications.
Sa suppression éventuelle est une opération séparée, prise en
charge par le référent AWS.

Retirer le mot de passe de la session locale après utilisation :

```bash
unset TF_VAR_db_password
```

## Procédures de secours

| Problème | Signe | Que faire |
|---|---|---|
| Identifiants du lab expirés | Plan ou apply en échec : `403 Forbidden` sur le state, ou `security token ... expired` | Le référent fait *Start Lab* et relance `./scripts/ci-secrets.sh`, **puis** on relance le job. Un run relancé avant le renouvellement garde les anciens identifiants : le relancer encore une fois |
| Console AWS : `voc-cancel-cred` | Tout est refusé dans la console | La session du lab est finie : *Start Lab* et rouvrir la console par le bouton *AWS* |
| State verrouillé | `Error acquiring the state lock` | Vérifier qu'aucun workflow ni membre n'a d'opération en cours, puis `terraform force-unlock <ID>` |
| Instance défaillante | Cible `unhealthy` | Rien à faire : l'ASG (`health_check_type = "ELB"`) la remplace |
| « Secret charge : non » | Page de l'ALB | Session Manager sur une instance, lire `/var/log/pizza-secret.log` (message d'erreur, jamais la valeur) |
| Dérive détectée | Job `drift` en échec | Corriger par une PR, jamais à la main dans la console |
| Référent absent | Lab de l'équipe inaccessible | La suppléante (Thiviya) refait la mise en place dans son lab avec son trigramme ; la CI redéploie tout depuis le code |

## Limites

- Pas de HTTPS : aucun domaine ni certificat valide dans le lab.
- Le Learner Lab refuse `instance_refresh` : une nouvelle version du module remplace l'ASG entier (création du nouveau, attente des instances saines, destruction de l'ancien).
- Identifiants de la CI recopiés à la main toutes les 4 h (pas d'OIDC dans le lab, voir `SECURITE.md`).
