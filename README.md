# pizza-del-esgi-infrastructure — Groupe 5

Résilience et réplication cross-région des logs S3 d'un Application Load Balancer.
Pilier DICT dominant : Disponibilité.

## Architecture
(schéma à insérer : EC2 Apache → Target Group → ALB → bucket logs us-east-1 → réplication → bucket us-east-2)

## Arborescence
- bootstrap/ : bucket S3 des states (state local)
- envs/dev, envs/prod : appellent le module terraform-aws-pizza-del-esgi

## Prérequis
Terraform >= 1.14, AWS CLI v2 et une session AWS valide du Learner Lab.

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
l'instance qui répond et « Secret chargé : oui ».
La valeur du secret ne doit jamais apparaître.

Une page qui répond avec « Secret chargé : non » ne valide pas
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

## Correspondance TP original ↔ ressources Terraform
| Étape du TP | Ressource(s) Terraform | Fichier du module |
|---|---|---|
| Serveur web Apache | aws_instance | compute.tf |
| Target Group | aws_lb_target_group, aws_lb_target_group_attachment | alb.tf |
| Application Load Balancer | aws_lb, aws_lb_listener | alb.tf |
| Bucket S3 des logs ALB | aws_s3_bucket (source) + policy | logging.tf |
| Second bucket, autre région | aws_s3_bucket (provider aws.replica) | logging.tf |
| Activation de la réplication | aws_s3_bucket_versioning x2, aws_iam_role, aws_s3_bucket_replication_configuration | logging.tf, iam.tf |
| Access logs vers S3 | bloc access_logs de aws_lb | alb.tf |
| Destruction | terraform destroy (voir section Destruction) | — |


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

## RTO / RPO et limites
(à rédiger)
