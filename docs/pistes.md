# Pistes d'évolution

Ce sont des intentions, pas des promesses : rien de ce qui suit n'est planifié. Le détail de ce qui est déjà fait est dans [historique.md](historique.md), et ce que le projet ne prouve pas est résumé dans le [README](../README.md).

## 1. Métier

- **Les retours de marchandise.** Le système ne les gère pas : `SHIPPED` reste la fin du parcours ([fonctionnel.md](fonctionnel.md)).
- **L'archivage ou la purge des anciennes données.**
- **Des données et des écrans de contrôle qualité.** Le modèle n'a aucune donnée de ce genre, et le métier est à connaître avant de les concevoir.

## 2. Performance

- **Un index sur le statut des lots.** Le total et la page de `RECEIVED` lisent encore 10 574 et 9 351 pages ([mesures.md, section 9.5](mesures.md#95-décisions-provisoires-et-hypothèse-g2-la-page-sans-tri-écrite-avant-la-mesure) et [mesures.md, section 9.6](mesures.md#96-mesures--après---hypothèses-h1-à-h5-écrites-avant-les-mesures)).
- **Une pagination par clé** (reprendre après le dernier numéro de lot vu, au lieu d'un numéro de page). La dernière page lit encore toute la table (10 424 pages). Cela changerait le contrat de l'API et de l'interface ([ADR 0008](adr/0008-listbatches-page-avant-jointure-total-recompile.md)).

## 3. Tests et essais

- **Des tests d'interface qui pilotent un vrai navigateur**, et un essai sur un vrai téléphone.
- **Les scénarios de recette que la CI ne rejoue pas.** La CI en rejoue 20 par l'API ; les 118 autres sont joués à la main ([recette.md, section 20](recette.md#20-scénarios-rejoués-par-la-ci-lot-17a)).
- **Le bouton « Fin » de la liste des lots.** Reproduire ses échecs à volonté (par exemple en limitant la mémoire de SQL Server) pour prouver la correction, et l'essayer dans l'interface web, pas seulement par l'API ([verification.md, section 11.3](verification.md#113-ce-qui-nest-pas-essayé) et [verification.md, section 13.3](verification.md#133-ce-qui-nest-pas-essayé)).

## 4. Données saisies

- **Les espaces au début ou à la fin des textes** (variété, codes) ne sont pas retirés : le lot 12b a décidé de ne pas les traiter ([ADR 0017](adr/0017-correction-de-la-fiche-du-lot.md), [verification.md, section 23.3](verification.md#233-ce-qui-nest-pas-essayé)).
- **Les anciennes données hors ordre.** `021` en a trouvé sur `TraceabilityTest` et aucune sur `TraceabilityDev` ; elles ne sont pas corrigées ([ADR 0018](adr/0018-heure-des-mouvements.md)).
- **L'heure des mouvements.** La limite exacte de 5 minutes n'est pas prouvée, et une heure passée est acceptée (saisie tardive) : aucune durée limite n'est connue du métier ([ADR 0018](adr/0018-heure-des-mouvements.md), [verification.md, section 24.3](verification.md#243-ce-qui-nest-pas-essayé)).

## 5. Versions et plateformes

- **React Router 8.** La version 8 existait au moment du choix et demandait Node 22.22.0 ou plus ; le Node actuel (22.23) le permet. Elle n'est pas essayée ([ADR 0006](adr/0006-interface-web-vite-react.md)).
- **L'écart de Node entre la CI et l'image `web`.** La tâche `frontend` de la CI joue les tests de l'interface sous Node 22 (réglé à la main dans `ci.yml`), alors que `web/Dockerfile` est passé à Node 26 avec une mise à jour de Dependabot ([ci.md](ci.md#8-mises-à-jour-de-dependabot-fusionnées)). Trois solutions : aligner l'image sur Node 22, passer `ci.yml` et [demarrage.md](demarrage.md) à Node 26, ou tester sur les deux versions.
- **La pile de démonstration sur un Mac à puce Apple.** L'image de SQL Server 2025 n'existe qu'en AMD64 ; il faudrait l'émulation. Non essayée, et la CI (machines AMD64) ne la couvre pas.

## 6. Journal et santé de l'API

- **Un appel annulé par le navigateur** est écrit comme une erreur grave dans le journal de l'API (observé au lot 4a, rien n'a été changé : [verification.md, section 11.3](verification.md#113-ce-qui-nest-pas-essayé) et [verification.md, section 12.3](verification.md#123-ce-qui-nest-pas-essayé)).
- **Un point de santé** : une route comme `/health`, que Docker ou un outil de surveillance appellerait pour savoir si l'API répond. Il n'y en a pas, et dans `compose.yaml` seul `sql` a un contrôle de santé.

## 7. Chaîne d'approvisionnement

- **La soumission automatique de dépendances pour NuGet.** Le graphe de dépendances de GitHub ne montre aucun paquet indirect ([verification.md, section 32.3](verification.md#323-ce-qui-nest-pas-essayé)) ; ce réglage les ajouterait, et Dependabot les surveillerait. Non essayé : il passe par GitHub Actions.
