# Reste à faire — Pizza del ESGI (groupe 5)

Projet démarré le 24/11/2026, sans checkpoint en séance : fiche remplie le **29/11/2026** avec l'état réel du dépôt, sur le modèle du support de cours (séance 9).

## État au 29/11/2026

- [ ] dev déployé par la CI, l'ALB répond
- [x] secret en Parameter Store, dépôt propre
- [x] prod : environnement protégé, plan lu

## Reste à faire avant le gel (trois items maximum)

| # | Item | Qui | Quand | Fait |
|---|---|---|---|---|
| 1 | Module « pile web » v1.0.0 (SG, Launch Template, ALB, target group, listener, ASG, `templatefile` de `bootstrap.sh`), appel depuis `envs/dev` et `envs/prod`, dev qui répond derrière l'ALB | Prisca, Thiviya | 30/11, 12h | [x] |
| 2 | `bootstrap.sh` testé sur les instances : la page affiche l'environnement et « Secret chargé : oui » ; checkov sur le module | Yannis | 30/11, 15h | [x] |
| 3 | `README.md` réécrit (déployer de zéro, vérifier, détruire, procédure de secours) et `CONTRIBUTING.md` | Mateo, Thiviya | 30/11, 17h | [x] |

## Point au 30/11/2026

- Module en `v1.0.2` : `v1.0.1` corrigeait la lecture du secret (5 essais) et ajoutait l'identifiant d'instance sur la page ; `v1.0.2` remplace l'ASG à chaque version du Launch Template, car le Learner Lab refuse `instance_refresh`.
- dev et prod répondent derrière l'ALB : environnement, identifiant d'instance, « Secret charge : oui ».
- checkov : 0 échec sur le projet et sur le module, chaque contrôle restant est justifié dans `SECURITE.md`.

## Date de gel

Tag `rendu-final` : **lundi 30/11/2026, 18h59**.

## Signatures

Chaque membre signe en approuvant la pull request qui ajoute cette fiche (nom et date dans l'historique GitHub).

| Membre | Compte GitHub |
|---|---|
| Mateo | `mateoBG77` |
| Prisca | `Priisk` |
| Thiviya | `thiviya30` |
| Yannis | `Yvns1` |
