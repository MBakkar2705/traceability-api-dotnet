# ADR 0023 : qualité du code et CI reproductible : règles décrites par `.editorconfig`, avertissements bloquants en CI, paquets NuGet verrouillés, couverture affichée, tests de la pile jamais ignorés

Statut : **Accepté** (2026-12-02)

## Contexte

Après le lot 17a, la CI vérifie le format C# avec les règles par défaut : aucun fichier ne décrit les règles du code. Un avertissement du compilateur ne bloque rien. Les paquets NuGet sont restaurés sans que rien n'enregistre leur version exacte, paquets indirects compris : rien ne garantit que deux exécutions de la CI restaurent la même chose, ni que l'image Docker contient les versions qui ont été testées. Aucun chiffre ne dit quelles lignes de C# les tests jouent. Enfin, les 20 tests de la pile s'ignorent sans bruit quand leurs variables manquent : le rapport reste vert ([ADR 0022](0022-recette-automatisee.md)). Le lot 17a a reporté ces points ici.

## Décision

- **Des règles minimales dans `.editorconfig`, qui décrivent le code existant.** Indentation de 4 espaces, ligne finale, directives `using` groupées. Trois règles d'analyse sont désactivées, chacune pour un dossier et avec sa raison écrite dans le fichier : `CA1707` dans `tests/` (le nom d'un test commence par l'identifiant du scénario, `R09_01` : les soulignés sont voulus), `CA1711` dans `tests/` (une définition de collection xUnit porte le nom de ce qu'elle groupe) et `CA1848` dans `src/` (conseil de performance pour des journaux fréquents ; le gestionnaire d'exceptions journalise une erreur rare).
- **Analyseurs en mode `Recommended`** (`AnalysisMode`, dans `Directory.Build.props` à la racine). Le code des tests est corrigé là où l'analyseur a raison : culture ou comparaison ordinale (`CA1305`, `CA1310`) et une méthode rendue `static` (`CA1822`), soit 10 avertissements sur 8 lignes de 4 fichiers, sans changer le comportement des tests. `src/` n'a demandé aucune correction.
- **Les avertissements bloquent seulement en CI.** Sous `CI=true` (GitHub Actions le définit), `TreatWarningsAsErrors` : un avertissement fait échouer la compilation. Sur le PC, ils restent des avertissements. Les avertissements d'audit NuGet (`NU1901` à `NU1904`) ne bloquent jamais : la base des failles change sans aucun changement du dépôt, et Dependabot les suit déjà ([ADR 0019](0019-chaine-d-approvisionnement.md)).
- **Cinq fichiers `packages.lock.json`**, un par projet : la version exacte et l'empreinte de chaque paquet, directs et indirects. Sous `CI=true`, le restore est verrouillé (`RestoreLockedMode`) : il échoue avec `NU1004` si un fichier n'est plus cohérent avec le projet. Le `Dockerfile` copie les fichiers de `src/Traceability.Api` et `src/Traceability.Data` avec leurs projets et restaure avec `--locked-mode` : l'image reçoit exactement les paquets enregistrés. Sur le PC, un restore ordinaire réécrit le fichier : le changement se voit dans `git status` et se commite avec le changement de version.
- **Un tableau de couverture dans le résumé du job `backend`**, pour chaque projet de test (unitaires, intégration) et chaque projet de code (`Api`, `Data`, et le total), calculé par `.github/scripts/coverage-summary.py` à partir des fichiers de `coverlet` (déjà présent dans les deux projets). Aucun seuil, aucun outil de plus. Seul le C# est mesuré : les procédures SQL ne le sont pas, les scripts SQL les contrôlent.
- **Les tests de la pile ne s'ignorent plus en silence.** La tâche `stack` garde la sortie de `dotnet test` dans un fichier, et une étape échoue si le total des tests manque, vaut 0, ou diffère du nombre de tests réussis.
- **Un seul lot** : aucun chantier n'a justifié de le couper en deux.

## Alternatives écartées

- **Tous les analyseurs et les règles de style** (`AnalysisMode` à `All`, règles de nommage appliquées). Plus de 200 avertissements de nommage dans les tests, à réécrire ou à exclure, pour un gain de forme : les noms portent l'identifiant du scénario du cahier.
- **Des avertissements bloquants aussi sur le PC.** Une variable pas encore utilisée en cours d'écriture bloquerait chaque essai ; la CI arrête de toute façon la fusion.
- **Les avertissements d'audit NuGet bloquants.** Un lot sans rapport avec les paquets deviendrait rouge le jour où une faille est publiée.
- **Un `Dockerfile` sans restore verrouillé.** L'image pourrait contenir d'autres versions que celles de la CI.
- **Un seuil de couverture, ou un outil ou un service extérieur de rapport.** Un seuil sur un chiffre dont l'évolution n'est pas connue serait arbitraire ; un service extérieur ajoute un outil et un secret pour un tableau obtenu sans eux.
- **Mesurer la couverture du projet de la pile.** Ses tests appellent l'API par HTTP : le code mesuré serait celui du test, pas celui de l'API.
- **Fixer le nombre attendu de tests de la pile (20).** Le contrôle casserait à chaque scénario ajouté.
- **Deux lots** (analyse et format d'un côté, verrouillage et couverture de l'autre). Aucun chantier n'est assez gros pour le justifier.

## Conséquences

Positives :

- Un avertissement du compilateur ou un fichier de verrouillage périmé fait échouer la CI : vu à l'exécution n° 178 pour le verrouillage ([verification.md](../verification.md), section 32, T14) et sur le code non corrigé pour les avertissements (T1).
- La CI et l'image Docker restaurent les paquets enregistrés dans les fichiers : `NU1004` vu dans `backend`, `docker` et `stack` (T14).
- Chaque exécution de `backend` affiche un tableau de couverture (T12).
- Un test de la pile sauté fait échouer `stack` (T13).

À prendre en compte :

- **Les fichiers suivent les versions.** Chaque changement de version d'un paquet modifie un à cinq fichiers de verrouillage, à commiter avec lui.
- **Dependabot.** Sur ses pull requests NuGet, il ne met à jour que le fichier du projet qui contient le paquet : la CI échoue en `NU1004`. Le remède se fait sur la branche : `dotnet restore Traceability.slnx --force-evaluate`, commit, push ([verification.md](../verification.md), section 33).
- **Le verrouillage ne joue que sur une machine propre.** Quand `obj/` existe, le restore se déclare « à jour » sans relire les fichiers (T7) : c'est le cas du runner de la CI, pas d'un PC.
- **Un `Directory.Build.props` invalide ne se voit pas dans `dotnet restore`.** Un commentaire XML contenant deux tirets a fait répondre « Restauration terminée » sans créer de fichier de verrouillage ; l'erreur n'apparaissait qu'avec `dotnet msbuild` (T4).
- **Le contrôle des tests de la pile lit le texte de la console.** Si une version du SDK change ce texte, il échoue bruyamment plutôt qu'en silence.
- **Le tableau de couverture est informatif** : sans seuil, rien ne bloque.

## Notes

- 2026-12-02 (lot 17b) : décisions prises pendant le lot, sur les commits `c874589`, `91096e4` et `50bfd58`. Constat et points non essayés : [verification.md](../verification.md), section 32.
- 2026-12-02 (lot 17b, fusion) : fusionné par la pull request n° 58 (commit `fe3cde8`) ; CI de la pull request et de `main` vertes : [verification.md](../verification.md), section 32, T16 et T17.
- 2026-12-05 (après `v1.0.0`) : constat sur les pull requests de Dependabot n° 67 et 68 : [verification.md](../verification.md), section 33.
