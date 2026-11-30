# Architecture — Pizza del ESGI

Une page web statique (la carte de la pizzeria), servie par nginx sur au moins deux instances derrière un Application Load Balancer, dans deux environnements identiques : **dev** et **prod**. Tout est décrit en Terraform et déployé par GitHub Actions dans le Learner Lab du référent AWS (us-east-1).

## Schéma

```text
                Internet
                   |
                   | HTTP 80
                   v
        +----------------------+
        |  ALB  (SG ALB)       |   module "pile web" (dépôt terraform-aws-pizza-del-esgi, appelé par tag)
        +----------------------+
             |            |        le SG web n'accepte que le SG de l'ALB
             v            v
     +-------------+ +-------------+
     | Instance    | | Instance    |   ASG : min 2, health_check_type = "ELB"
     | us-east-1a  | | us-east-1b  |   Launch Template : Debian 12, IMDSv2, LabInstanceProfile
     | nginx       | | nginx       |   bootstrap.sh passé par templatefile
     +-------------+ +-------------+
             |            |
             | ssm:GetParameter (au démarrage, valeur jamais affichée)
             v            v
     Parameter Store : /pizza-del-esgi/<env>/db_password  (SecureString, écrit en value_wo)

     VPC du registre (terraform-aws-modules/vpc 6.0.0) : 2 zones, 2 subnets publics, sans NAT
     dev = 10.0.0.0/16      prod = 10.1.0.0/16

     State : bucket S3 pizza-del-esgi-tfstate-mca (créé à la CLI, versionné, chiffré, use_lockfile)
             clés pizza-del-esgi/dev/terraform.tfstate et pizza-del-esgi/prod/terraform.tfstate

     CI GitHub Actions : PR -> fmt, validate, plan en commentaire, checkov
                         merge -> apply dev (depuis le fichier de plan) -> approbation -> apply prod
                         à la demande -> job de dérive (plan -detailed-exitcode)
```

## Où se trouve chaque partie

| Partie | Fichiers |
|---|---|
| State partagé | `scripts/creer-bucket-state.sh`, `envs/*/backend.tf` |
| Réseau | `envs/*/network.tf` |
| Appel du module, AMI | `envs/*/main.tf` |
| Secret | `envs/*/secrets.tf`, `envs/*/variables.tf` |
| Module « pile web » (SG, Launch Template, ALB, target group, listener, ASG) | dépôt `terraform-aws-pizza-del-esgi` : `main.tf`, `variables.tf`, `outputs.tf`, `bootstrap.sh` |
| CI | `.github/workflows/terraform-pr.yml`, `.github/workflows/terraform-apply.yml`, `scripts/ci-secrets.sh` |
| Extension | `scripts/admin-ssm.sh` |
| Sécurité | `SECURITE.md`, `ci_oidc_compte_classique.tf.exemple` |

## Décisions prises

| Décision | Raison |
|---|---|
| Deux dossiers `envs/dev` et `envs/prod`, identiques sauf la clé du backend et les variables | Deux states séparés, visibles dans le code ; une erreur en dev ne touche pas prod |
| Module « pile web » dans son propre dépôt, appelé par `?ref=<tag>` (aujourd'hui `v1.0.3`) | dev et prod utilisent un code figé ; une évolution du module ne s'applique qu'en changeant le tag |
| Aucun bloc `provider` dans le module | L'environnement appelant choisit la région et les tags par défaut |
| ASG avec `health_check_type = "ELB"`, minimum 2 instances sur 2 zones | Une instance dont la page ne répond plus est remplacée ; la perte d'une zone ne coupe pas le site |
| Nom de l'ASG qui contient la version du Launch Template, `create_before_destroy`, `wait_for_elb_capacity` | Une nouvelle version de `bootstrap.sh` crée un nouvel ASG ; l'ancien n'est détruit qu'une fois les nouvelles instances saines derrière l'ALB : pas de coupure |
| Subnets publics, instances avec IP publique, aucun port ouvert vers elles depuis Internet | Pas de NAT ; seul le SG de l'ALB peut joindre le SG web |
| Amorçage court (`bootstrap.sh` : nginx, une lecture du secret, une page) | Le CDC exige un démarrage court ; les instances sont vite déclarées saines par l'ALB |
| Secret revérifié chaque minute par un timer systemd (`v1.0.3`) | Une instance lancée pendant une coupure du lab (identifiants refusés) passe d'elle-même à « oui » ; la page reflète toujours l'état réel. Pourquoi une minute : un seul appel `ssm:GetParameter` par instance (120 par heure et par environnement, très loin de la limite de 40 par seconde, non facturé), une ou deux secondes de calcul, un journal qui ne grossit qu'en cas d'échec ; la page est juste moins d'une minute après le retour du lab (première vérification 30 s après le démarrage) |
| Secret en Parameter Store, `value_wo` + variable `ephemeral` | Le mot de passe n'apparaît ni dans le code, ni dans le plan, ni dans le state (détails : `SECURITE.md`) |
| Apply de dev au merge, prod derrière l'environnement protégé `prod` | Rien n'arrive en prod sans relecture humaine du plan |

## Alternatives écartées

| Écarté | Raison |
|---|---|
| `instance_refresh` de l'ASG | Refusé par le Learner Lab (`autoscaling:StartInstanceRefresh`, refus explicite) : l'apply de `v1.0.1` a échoué ; remplacé par la recréation de l'ASG (`v1.0.2`) |
| NAT Gateway | Inutile (instances en subnets publics) et facturée à l'heure |
| Workspaces Terraform | Interdits par le CDC : deux dossiers et deux clés de state |
| Ressource `aws_s3_bucket` pour le state | Le bucket doit exister avant le premier `init`, et le lab refuse cette ressource : créé à la CLI |
| OIDC GitHub → AWS appliqué | Le lab interdit de créer le rôle IAM et le fournisseur ; identifiants de session recopiés par `scripts/ci-secrets.sh`, OIDC écrit en `.exemple` |
| HTTPS | Pas de domaine dans le lab ; seul un certificat autosigné serait possible |
| Base de données RDS | Allonge chaque apply et chaque destroy ; hors du temps disponible |
| Clé KMS du client (CMK) pour le secret | Payante, sans utilité dans un lab détruit chaque soir ; la clé `aws/ssm` chiffre déjà le paramètre |
| Ansible au démarrage | Rallonge l'amorçage ; un script shell suffit pour une page statique |
| Secrets Manager | Payant ; Parameter Store est imposé par le CDC |

## Extension choisie : administration sans SSH

- Aucun port 22, aucune `aws_key_pair` dans le code.
- `scripts/admin-ssm.sh <nom de l'ASG>` envoie une commande SSM Run Command (`AWS-RunShellScript`) à toutes les instances en service : vérification de la configuration nginx, rechargement, état du service.
- Prérequis : l'agent SSM sur l'instance et le profil `LabInstanceProfile`. Aucune ressource facturée en plus.
- L'agent SSM n'est pas toujours préinstallé sur les AMI Debian : `bootstrap.sh` l'installe après le démarrage de nginx, sans bloquer le site s'il échoue.
