# ADR 0010 : protection de `main` par un ruleset GitHub : pull request obligatoire, vérifications `backend` et `frontend` exigées

Statut : **Accepté** (2026-10-26)

## Contexte

Le lot 6 a mis en place la CI ([ADR 0009](0009-integration-continue-github-actions.md)). Une CI qui n'empêche rien reste une information : le 2026-10-26, avant ce réglage, la page d'accueil du dépôt affichait « Your main branch isn't protected » et la page Settings, Branches ne listait aucune règle. Rien n'empêchait donc de pousser directement sur `main`, de la supprimer, de réécrire son historique avec une poussée forcée, ni de fusionner une pull request dont la CI est rouge. Seules la discipline et le `CLAUDE.md` (« un lot = une branche = une PR ») s'y opposaient. Le but était de se rapprocher d'une pratique d'entreprise, où la branche principale est protégée.

## Décision

Un ruleset GitHub nommé `protect-main`, **actif**, qui vise la branche par défaut (la page affiche « Applies to 1 target: `main` »), avec :

- **Suppression interdite** (« Restrict deletions ») et **poussées forcées interdites** (« Block force pushes ») ;
- **Pull request obligatoire avant fusion**, avec **0 approbation requise** ; les autres réglages de cette règle restent décochés, et les trois modes de fusion (Merge, Squash, Rebase) restent autorisés ;
- **Vérifications exigées** : `backend` et `frontend` (source : GitHub Actions). L'option « Require branches to be up to date before merging » n'est pas cochée ;
- **Bypass list vide** : aucun rôle, équipe ni utilisateur n'est exempté de la règle.

C'est un réglage du dépôt sur GitHub : il n'est pas dans les fichiers du dépôt. Le constat est dans [verification.md](../verification.md), section 14.10.

## Alternatives écartées

- **Ne pas protéger `main`** (la situation d'avant). Seule la discipline empêcherait de fusionner une CI rouge.
- **Une règle « classique » de protection de branche** au lieu d'un ruleset. La page de réglages de GitHub indique que les rulesets sont la méthode recommandée et que les règles classiques offrent moins de possibilités. Non essayée.
- **Exiger une ou plusieurs approbations de relecture.** Écarté : le projet est mené seul, et selon GitHub l'auteur d'une pull request ne peut pas approuver la sienne. La relecture reste celle que décrit le `CLAUDE.md` : la personne qui mène le projet relit, commite et fusionne.
- **Exiger « branche à jour avant fusion ».** Écarté : la CI d'une pull request teste déjà la fusion avec `main` ([verification.md](../verification.md) 14.6) ; l'option ajouterait surtout des relances.
- **Exiger un historique linéaire ou limiter les modes de fusion.** Écarté : les onze pull requests précédentes ont été fusionnées avec un commit de fusion, et les hashes cités dans la documentation restent ainsi dans l'historique de `main`.
- **Exempter le propriétaire du dépôt** (bypass). Écarté : il pourrait alors contourner sa propre règle.

## Conséquences

Positives :

- Plus de poussée directe sur `main`, plus de suppression ni de poussée forcée : tout passe par une pull request.
- La règle exige que `backend` et `frontend` réussissent avant la fusion. Sur la pull request n° 12, les quatre vérifications (`backend` et `frontend`, pour les déclenchements `push` et `pull_request`) portent l'étiquette « Required » ([verification.md](../verification.md) 14.10).

Négatives :

- Le réglage n'est ni versionné ni rejouable depuis le code : il se vérifie seulement dans les réglages de GitHub.
- Les noms exigés sont ceux des tâches de `ci.yml`. Si on renomme une tâche sans changer la règle, la vérification exigée ne sera plus jamais rapportée et les fusions devraient être bloquées. Non essayé.
- La bypass list est vide : si la CI tombe en panne (par exemple un secret manquant), la fusion est bloquée tant que la règle n'est pas modifiée ou désactivée dans les réglages.
- Un changement, même d'une ligne de documentation, passe par une branche et une pull request.
- Une pull request venant d'un fork n'aurait pas le secret de la CI ([ADR 0009](0009-integration-continue-github-actions.md)) : sa tâche `backend` échouerait et la règle bloquerait sa fusion. Non essayé.
- Que la règle empêche réellement de fusionner une CI rouge n'est pas encore observé : l'essai est décrit dans [verification.md](../verification.md), section 14.11.

## Notes

- 2026-10-26 : règle créée entre 20:00 et 20:02 (heure locale = UTC). Constat sur la pull request n° 12 vers 20:04 : les quatre vérifications sont « Required » et réussies (`backend` 54 s et 1 min, `frontend` 30 s et 22 s).
- 2026-10-26 (soir) : essai du test cassé sur une branche jetable (pull request n° 13, fermée sans fusion). Observé : `backend` rouge, et GitHub affiche « Merging is blocked due to failing merge requirements » : la dernière conséquence négative ci-dessus (blocage non observé) est levée pour la fusion. Une poussée directe, la suppression de `main` et une poussée forcée n'ont pas été essayées. Détail : [verification.md](../verification.md), section 14.12.
- 2026-11-04 (lot 9) : la tâche `docker` est ajoutée aux vérifications exigées de `protect-main` ; après enregistrement et rechargement de la page, la liste montre `backend`, `frontend` et `docker` (source : GitHub Actions), et les autres options visibles n'ont pas changé. La décision ci-dessus, qui liste `backend` et `frontend`, n'est pas modifiée : cette note la complète. Observé sur la pull request jetable n° 17 (`Dockerfile` cassé, fermée sans fusion) : `docker` rouge pour `push` et pour `pull_request`, les deux marquées « Required », `backend` et `frontend` verts, et le bouton « Merge pull request » grisé. Le texte exact affiché à la place du bouton n'a pas été relevé. La conséquence négative sur le renommage d'une tâche vaut aussi pour `docker` ; non essayé. Détail : [verification.md](../verification.md), section 17, G22 à G24.
- 2026-12-01 (lot 17a) : la tâche `stack` est ajoutée aux vérifications exigées de `protect-main` avant la fusion de la pull request n° 55 ; le ruleset liste `backend`, `frontend`, `docker` et `stack` (source : GitHub Actions). Observé sur la pull request n° 55 : `stack (push)` et `stack (pull_request)` sont « Required » et vertes. La décision ci-dessus, qui liste `backend` et `frontend`, n'est pas modifiée : cette note la complète. La conséquence négative sur le renommage d'une tâche vaut aussi pour `stack` ; non essayé. Détail : [verification.md](../verification.md), section 31.2, T13.
