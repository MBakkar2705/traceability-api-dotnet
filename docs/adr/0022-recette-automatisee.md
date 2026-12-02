# ADR 0022 : recette automatisée : 20 scénarios du cahier rejoués par la CI sur la pile Docker Compose, avec de vrais jetons de Keycloak

Statut : **Accepté** (2026-12-01)

## Contexte

Le cahier de recette ([recette.md](../recette.md)) compte 138 scénarios joués à la main sur `TraceabilityAcceptance`. La CI n'en rejoue aucun. Elle protège les règles par `006`, `012`, les tests d'intégration C# et ceux de l'interface, mais ces tests remplacent Keycloak par un faux schéma d'authentification. Personne ne vérifie donc automatiquement que toute la chaîne tient avec un vrai jeton : Keycloak, les rôles, l'API, le compte limité `traceability_api`, SQL Server, le masquage du nom de l'auteur selon le rôle. La pile Docker Compose (lot 14) n'a par ailleurs jamais été lancée par la CI, ni sous Linux. Le lot 15 a reporté ici des points de qualité de la CI.

## Décision

- **Portée : 20 scénarios, tous par l'API**, ceux qu'un vrai jeton est seul à prouver : R99-01 et R99-02 (le jeton, l'identité, un 404 et un 401), R07-01, R07-02, R07-03 et R07-05 (l'auteur vient du jeton, jamais de la demande) et R09-01 à R09-14 (les rôles : refus 403 et 401, `authorName` masqué ou visible). Les règles métier ne sont pas rejouées : chaque code d'erreur de 50100 à 50409 figure déjà dans `006` et dans les tests d'intégration. Les scénarios par l'interface ou par SQL (R07-04, R09-15, R09-16) restent manuels. Le cahier reste à 138 scénarios ; sa section 20 liste les 20.
- **Les données de la pile suffisent.** La démonstration contient déjà `FERME-NORD`, `FERME-SUD` et les quatre stations du cahier : la préparation R00 n'est pas rejouée (elle donnerait un 409). Chaque groupe crée son propre lot, avec un code daté à la seconde.
- **Un projet xUnit, `tests/Traceability.StackTests`**, dans la solution et sans référence aux autres projets : il appelle l'API par HTTP et demande ses jetons à Keycloak par le flux mot de passe du client `traceability-trial`, comme `Get-Trial`. Le nom de chaque test commence par l'identifiant du scénario. L'adresse et le mot de passe viennent de variables `STACK_*` ; sans elles, les tests sont ignorés et `dotnet test Traceability.slnx` reste utilisable sans pile.
- **Une tâche `stack` dans `ci.yml`**, à côté de `backend`, `frontend` et `docker` : mots de passe jetables tirés à chaque exécution (comme au lot 16a, aucun secret ajouté), SQL Server démarré seul puis attendu « healthy » (le contournement du PC), puis `docker compose up -d --build`, création du compte `norole-test`, contrôle que `.env` reste hors des images, tests, et journaux des conteneurs en cas d'échec.
- **Obligatoire dès le départ** : `stack` rejoint les vérifications exigées de `protect-main` après son premier passage au vert sur la pull request (réglage de GitHub, fait par Mohamed).
- **L'audit SQL Server reste actif** pendant les tests : la CI essaie la pile telle qu'elle est livrée. `028` contrôle déjà l'audit.
- **`norole-test` est créé par la tâche** avec `kcadm.sh`, pas par `keycloak-init.sh` : la démonstration garde un compte par rôle (décision du lot 14).
- **Petits durcissements de `ci.yml`, dans la même modification** : `persist-credentials: false` sur les `checkout`, trois essais de l'installation de `sqlcmd` (une étape avait échoué avec un 403 de `packages.microsoft.com`, exécution n° 147), vérification du format C# (`dotnet format --verify-no-changes`), contrôle que `.env` ne part pas dans les images.
- **Hors du lot (lot 17b, non conçu)** : `.editorconfig` et analyseurs, rapport de couverture, fichiers de verrouillage NuGet, et un contrôle que la tâche `stack` n'ignore aucun test.

## Alternatives écartées

- **Seulement l'essai de la pile** (démarrage, `ps -a`), sans scénario. Il dirait que la pile démarre sous Linux, pas que les jetons, les rôles et le masquage tiennent. Le démarrage est inclus, comme étape préalable.
- **Rejouer les 122 scénarios de l'API.** Beaucoup doublent `006` et les tests d'intégration : plus de minutes de CI et de maintenance pour peu de preuve en plus.
- **Un scénario par règle métier en plus (une douzaine).** Chaque règle serait prouvée une troisième fois, à travers Keycloak, avec une CI plus longue.
- **Rejouer `recette-outils.ps1`.** Plus fidèle aux commandes du cahier, mais `Get-Trial` demande une saisie masquée et vise `https://localhost:7080` : il faudrait l'adapter, puis le régler par essais successifs de `ci.yml`.
- **Un second fichier de workflow.** Il aurait ses propres déclencheurs, mais deux fichiers à maintenir ; presque tout changement (API, base, compose) concerne la pile, donc un filtre de chemins économiserait peu.
- **Une tâche non obligatoire jusqu'à observation.** Elle limitait le risque d'un échec sans cause réelle (`sql` a planté trois fois sur le PC, l'installation de `sqlcmd` une fois sur GitHub). Écartée : un contrôle qu'on peut ignorer quand il est rouge ne protège pas ; le risque de blocage est accepté.
- **Supprimer l'audit avant les tests**, comme `028`. Les tests porteraient sur une pile différente de celle qu'un visiteur lance.
- **Laisser R09-13 manuel** (19 scénarios). Le cas « jeton valide sans aucun rôle » ne serait plus prouvé avec un vrai jeton que par l'essai à la main.
- **Ajouter `norole-test` à `keycloak-init.sh`.** Cinquième compte dans la démonstration publique, contre la décision du lot 14.
- **Tout mettre dans le lot 17**, éléments lourds compris : une pull request difficile à relire, et un problème de format bloquerait la preuve de la pile.
- **Pile et tests seuls, petits durcissements reportés avec les lourds.** Une seule modification de `ci.yml` vaut mieux que deux.
- **Dans le cahier, une colonne de plus dans chaque tableau** (14 groupes à modifier), ou **rien** (seulement `verification.md`). Une section ajoutée en fin de cahier laisse les statuts des essais à la main intacts.

## Conséquences

Positives :

- La CI démarre la pile sous Linux (`ubuntu-24.04`, images fixées) et y rejoue 20 scénarios avec de vrais jetons : 20 sur 20 à l'exécution n° 165 ([verification.md](../verification.md), section 31).
- Le cas « jeton valide sans rôle » (403), les refus par rôle et le masquage de l'auteur sont rejoués à chaque push.
- La précaution manuelle avant une pull request de Dependabot qui touche `compose.yaml` ou `web/` est en principe reprise par la tâche `stack` (déduit, à confirmer à la première de ces pull requests).
- Le format C# est vérifié sous Linux.

À prendre en compte :

- **Un contrôle exigé peut bloquer.** `stack` est exigée pour fusionner : un échec sans cause réelle (arrêt de `sql`, réseau) bloque les fusions jusqu'à une relance.
- **Tests ignorés.** Sans les variables `STACK_*`, les 20 tests sont ignorés et le rapport reste vert. La tâche pose elle-même ces variables ; un contrôle « aucun test ignoré » est prévu au lot 17b.
- **Lots ajoutés.** Sur une pile qui reste en place, chaque exécution ajoute trois lots (codes datés) jusqu'au `docker compose down`.

## Notes

- 2026-12-01 (lot 17a) : décisions prises pendant le lot, sur les commits `1ebfd35`, `49dee09` et `f2be32a`. Constat et points non prouvés : [verification.md](../verification.md), section 31.
- 2026-12-02 (lot 17b) : le contrôle « aucun test ignoré » prévu dans les conséquences est en place : une étape de la tâche `stack` échoue si le total des tests manque, vaut 0 ou diffère du nombre de tests réussis (essayé avec un test sauté : `Total: 20, passed: 19`, la tâche devient rouge). Les points « hors du lot » de cet ADR (`.editorconfig` et analyseurs, couverture, fichiers de verrouillage NuGet) sont réglés par l'[ADR 0023](0023-qualite-du-code-et-ci-reproductible.md) ; constat : [verification.md](../verification.md), section 32.
