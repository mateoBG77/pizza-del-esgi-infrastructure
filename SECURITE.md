# Sécurité — Pizza del ESGI

Ce document décrit les protections en place, le résultat du scan checkov, la politique IAM que l'on appliquerait hors du Learner Lab, et l'écart entre la CI actuelle et OIDC.

## 1. Le secret de chaque environnement

| Élément | Choix | Fichier |
|---|---|---|
| Stockage | Paramètre SSM `SecureString`, un par environnement : `/pizza-del-esgi/dev/db_password`, `/pizza-del-esgi/prod/db_password` | `envs/*/secrets.tf` |
| Chiffrement | Clé KMS gérée par AWS `aws/ssm` (voir la justification `CKV_AWS_337`) | `envs/*/secrets.tf` |
| Écriture | `value_wo` (*write-only*) : la valeur est envoyée à AWS mais n'est **jamais écrite dans le state**. `value_wo_version` sert à pousser un nouveau mot de passe (on l'augmente de 1) | `envs/*/secrets.tf` |
| Variable | `db_password` : `ephemeral = true` (absente du plan et du state), `sensitive = true` (masquée dans les sorties), **aucune valeur par défaut**, 16 caractères minimum | `envs/*/variables.tf` |
| Origine de la valeur | Secrets GitHub `DB_PASSWORD_DEV` et `DB_PASSWORD_PROD` (générés aléatoirement), passés en `TF_VAR_db_password` par la CI. Jamais dans un fichier : `*.tfvars` est dans `.gitignore` | `.github/workflows/*.yml` |
| Lecture | Au démarrage, `bootstrap.sh` (dépôt du module) lit le paramètre avec le profil `LabInstanceProfile`. La sortie de la commande part dans `/dev/null` : la valeur n'est ni affichée, ni écrite sur le disque, ni dans les logs | `bootstrap.sh` |
| Preuve | La page `/` affiche seulement « Secret chargé : oui » (ou « non »), jamais la valeur | `bootstrap.sh` |

Le chemin du paramètre est passé au script par `templatefile` : le script ne contient ni secret, ni nom d'environnement codé en dur.

## 2. Instances et réseau

- **IMDSv2 obligatoire** sur le Launch Template (`http_tokens = "required"`) : une requête vers les métadonnées sans jeton est refusée, ce qui bloque les attaques de type SSRF qui volent les identifiants du profil. `bootstrap.sh` demande lui-même un jeton avant de lire la région.
- **Chaîne de groupes de sécurité** : seul le SG de l'ALB accepte le trafic HTTP depuis Internet ; le SG web n'accepte que le SG de l'ALB. Les instances ont une IP publique (subnets publics, pas de NAT), mais aucun port ne leur est ouvert depuis Internet.
- **Aucun SSH** : pas de port 22, pas de `aws_key_pair`. L'administration passe par SSM Run Command (`scripts/admin-ssm.sh`, extension de l'équipe).
- **State** : bucket S3 versionné, chiffré (AES256), accès public bloqué, HTTPS obligatoire, verrou `use_lockfile`. Il ne contient pas le mot de passe grâce à `value_wo` et `ephemeral`.

## 3. Scan checkov

Le scan tourne sur chaque pull request (job `checkov` de `.github/workflows/terraform-pr.yml`) et sur le poste :

```bash
checkov -d . --framework terraform,github_actions --compact --quiet
```

Résultat du dépôt projet au 30/11/2026 : **0 échec, 6 justifiés** (3 cas, chacun en dev et en prod). Workflows GitHub : 0 échec.

| Contrôle | Où | Décision | Raison |
|---|---|---|---|
| `CKV_AWS_337` : paramètre SSM chiffré par une clé KMS du client (CMK) | `envs/*/secrets.tf` | Justifié | Le SecureString est déjà chiffré par la clé gérée par AWS `aws/ssm`. Une CMK coûte environ 1 $ par mois et sert surtout à partager ou à restreindre une clé entre comptes : rien de tel dans un lab détruit chaque soir |
| `CKV_TF_1` : source de module figée par un hash de commit | `envs/*/network.tf` | Justifié | Le CDC impose le module VPC du registre officiel ; le registre ne fonctionne qu'avec des versions. La version est figée exactement (`6.0.0`, pas `~> 6.0`) |
| `CKV_TF_1` (même contrôle) | `envs/*/main.tf` | Justifié | Le module « pile web » de l'équipe est appelé par tag de version (`?ref=v1.0.2`), comme le demande le cours. Un hash serait illisible ; changer de version = changer le tag dans une PR relue |

Une justification s'écrit dans le bloc concerné : `#checkov:skip=<ID>:<raison>`.

**Dépôt du module « pile web »** (`main.tf`) : **0 échec, 9 justifiés**.

| Contrôle | Ressource | Raison |
|---|---|---|
| `CKV_AWS_260` : port 80 ouvert à 0.0.0.0/0 | SG de l'ALB | L'ALB public est la seule porte d'entrée du site ; les instances ne sont joignables que depuis le SG de l'ALB |
| `CKV_AWS_260` | SG web | Faux positif : la source est le SG de l'ALB (`referenced_security_group_id`), pas Internet |
| `CKV_AWS_150` : protection contre la suppression | ALB | Le lab est détruit chaque soir par `terraform destroy`, que la protection bloquerait |
| `CKV_AWS_91` : logs d'accès | ALB | Demande un bucket S3 en plus, hors périmètre d'une page statique |
| `CKV_AWS_2`, `CKV_AWS_103`, `CKV2_AWS_20` : HTTPS, TLS 1.2, redirection | listener, ALB | Pas de domaine ni de certificat valide dans le lab (section 6) |
| `CKV2_AWS_28` : WAF | ALB | Payant, hors budget du lab pour une page sans données |
| `CKV_AWS_378` : HTTP vers les cibles | target group | Trafic interne au VPC, aucun certificat sur les instances |

## 4. Politique IAM idéale

Le Learner Lab impose `LabInstanceProfile` (rôle `LabRole`), qui donne beaucoup plus de droits que nécessaire. Dans un compte classique, chaque environnement aurait son propre rôle d'instance, limité à ceci :

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "LireSonSecret",
      "Effect": "Allow",
      "Action": "ssm:GetParameter",
      "Resource": "arn:aws:ssm:us-east-1:<ACCOUNT_ID>:parameter/pizza-del-esgi/dev/*"
    }
  ]
}
```

- Une instance **dev** ne peut lire que les paramètres de dev, jamais ceux de prod (l'ARN de prod remplace `dev` par `prod`).
- `kms:Decrypt` n'est **pas** nécessaire avec la clé `aws/ssm` : sa politique de clé autorise déjà le déchiffrement par SSM pour le compte. Il faudrait l'ajouter, limité à cette clé, si l'on passait à une CMK.
- Pour l'extension SSM, on attacherait en plus la politique gérée `AmazonSSMManagedInstanceCore`, qui permet à l'agent SSM de recevoir les commandes.
- Aucun droit d'écriture : l'instance lit, Terraform écrit.

## 5. Identifiants de la CI et écart avec OIDC

**Aujourd'hui (Learner Lab)** : le lab interdit de créer des rôles IAM et des fournisseurs OIDC. La CI utilise donc les identifiants de session du lab (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`), stockés dans les secrets GitHub et recopiés à chaque *Start Lab* par `scripts/ci-secrets.sh`.

| | Learner Lab (actuel) | Compte classique (OIDC) |
|---|---|---|
| Clés stockées dans GitHub | Oui, 3 secrets | Aucune |
| Durée de vie | 4 h, recopie manuelle à chaque session | Environ 1 h, générées à chaque job |
| Droits | Ceux de `LabRole` (très larges) | Un rôle par usage : plan en lecture, apply dev, apply prod |
| Qui peut les utiliser | Tout workflow du dépôt | Seulement ce dépôt, et pour prod seulement l'environnement protégé `prod` (condition sur `sub`) |
| Fuite | Utilisables par n'importe qui jusqu'à expiration | Rien à voler : pas de clé stockée |

**Avec OIDC**, GitHub fournit à chaque job un jeton signé qui dit « je suis tel dépôt, telle branche, tel environnement ». AWS vérifie ce jeton et donne des droits temporaires au rôle prévu. La configuration est écrite dans `ci_oidc_compte_classique.tf.exemple` : elle n'est **pas appliquée**, car l'extension `.exemple` empêche Terraform de lire le fichier.

## 6. Limites connues

- Pas de HTTPS : aucun domaine ni certificat valide dans le lab (voir `CADRAGE.md`). Le site ne transporte aucune donnée sensible.
- `LabInstanceProfile` est trop large (voir la section 4).
- Les identifiants du lab sont partagés par toute la CI (voir la section 5).
