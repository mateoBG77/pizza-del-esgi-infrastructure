# Règles d'équipe — Pizza del ESGI (groupe 5)

Ces règles s'appliquent aux deux dépôts : `pizza-del-esgi-infrastructure` (le projet) et `terraform-aws-pizza-del-esgi` (le module). Les rôles et la répartition sont dans [CADRAGE.md](CADRAGE.md).

## 1. Branches et commits

- Personne ne pousse directement sur `main`, y compris le propriétaire du dépôt : la protection de branche le refuse.
- Une branche par changement, créée dans le dépôt d'équipe (jamais de fork : un workflow lancé depuis un fork ne reçoit pas les secrets).
- Nom de branche : `feat/<sujet>`, `fix/<sujet>`, `docs/<sujet>` ou `ci/<sujet>`.
- Message de commit : `<type>: <ce qui change>`, avec `feat`, `fix`, `docs`, `ci`, `sec` ou `chore`. Exemple : `fix(ci): plan sur toutes les PR`.
- Chacun commite depuis son poste, sous son propre nom (`git config user.name` et `user.email`) : la contribution est lue dans l'historique.

```bash
git switch main && git pull
git switch -c feat/<sujet>
# ... modifications ...
terraform fmt -recursive
git add <fichiers> && git commit -m "feat: <ce qui change>"
git push -u origin feat/<sujet>
gh pr create --base main --reviewer <pseudo-du-relecteur>
```

## 2. Avant d'ouvrir une pull request

- `terraform fmt -recursive` puis `terraform validate` dans chaque dossier modifié.
- Les changements d'infrastructure sont testés dans **son propre** Learner Lab, avec son propre bucket (`-backend-config="bucket=pizza-del-esgi-tfstate-<trigramme>"`), puis tout est détruit. La procédure est dans le README.
- Dev et prod restent identiques : une modification de `envs/dev` est reportée dans `envs/prod`. Seuls la clé du backend, `terraform.tfvars` et les `TF_VAR_` de la CI diffèrent.

## 3. Pull requests et relecture

- Toute modification passe par une pull request relue et approuvée par **un autre membre**, en tournant : chacun relit aussi les briques des autres.
- Un nouveau commit annule les approbations : il faut relire à nouveau.
- La CI poste le plan de dev et de prod en commentaire. Le relecteur le lit **en entier** avant d'approuver : ce qui sera créé, modifié et surtout détruit.
- Les statuts `plan (dev)` et `plan (prod)` sont obligatoires : une PR dont le fmt ou le plan échoue ne se fusionne pas.
- Après la fusion, la branche est supprimée (`gh pr merge <n> --merge --delete-branch`).

## 4. Déploiement

- Dev est déployé automatiquement par la CI à chaque fusion dans `main`.
- La prod attend l'approbation d'un membre de l'environnement `prod`, qui ne peut pas être celui qui a déclenché le déploiement. Il relit le plan de prod avant d'approuver.
- Pas d'`apply` en local sur les states de l'équipe : seule la CI déploie. Les opérations hors CI (destruction de fin de session, diagnostic) se font sur le poste du référent AWS, ou en sa présence.
- `terraform force-unlock` seulement après avoir vérifié qu'aucun workflow ni aucun membre n'a d'opération en cours.
- Une dérive détectée (job `drift`) se corrige par une PR, jamais par une modification à la main dans la console.

## 5. Learner Lab et identifiants

- L'infrastructure de l'équipe, le bucket de state et les identifiants de la CI vivent dans le lab du référent AWS (Mateo). Suppléante : Thiviya.
- À chaque *Start Lab*, le référent recopie ses identifiants dans les secrets du dépôt : `./scripts/ci-secrets.sh`. Ils expirent au bout de 4 h.
- Les autres membres n'ont besoin d'aucun identifiant de l'équipe : ils lancent `fmt` et `validate` en local et lisent le plan dans la PR.
- Les ressources facturées à l'heure (ALB, instances) sont détruites à la fin de chaque session de travail.
- Si le référent est absent, la suppléante crée son bucket, redéploie depuis le code dans son lab et remplace les secrets du dépôt par les siens.

## 6. Ce qui n'est jamais commité

- `*.tfstate`, `*.tfstate.*`, `.terraform/`, `*.tfplan`
- `terraform.tfvars` (seul `terraform.tfvars.example` est versionné)
- un mot de passe, une clé ou un identifiant AWS, même dans un commentaire ; une valeur par défaut sur `db_password`
- `*.pem`, `.env`

Les secrets passent par les secrets du dépôt GitHub (`AWS_*`, `DB_PASSWORD_DEV`, `DB_PASSWORD_PROD`) et arrivent dans Terraform en `TF_VAR_`.

## 7. Workflows

- `permissions:` minimales dans chaque workflow, jamais de `pull_request_target`.
- Seuls les membres de l'équipe et l'intervenant sont collaborateurs : un collaborateur peut lire les identifiants du lab en modifiant un workflow dans sa branche.

## 8. Le module et ses versions

- Le module est appelé par tag : `?ref=vX.Y.Z`, jamais par une branche.
- Un tag se pose sur un commit de `main` déjà fusionné par PR, avec `git tag -a`, puis on prévient l'équipe.
- Un tag publié ne se déplace et ne se supprime jamais (ruleset `tags-immuables`) : une erreur se corrige par une nouvelle version.
- Numérotation : correctif `vX.Y.Z+1`, nouveauté compatible `vX.Y+1.0`, changement qui oblige les appelants à modifier leur code `vX+1.0.0`. La table des versions du README du module est mise à jour à chaque tag.
- Une nouvelle version est d'abord appliquée en dev, puis en prod une fois dev vérifié.

## 9. Gel du dépôt

Le dépôt est gelé par le tag `rendu-final`, posé sur `main` avant la date de gel. Ce qui est poussé après ne compte pas.
