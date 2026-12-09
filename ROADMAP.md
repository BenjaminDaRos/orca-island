# Roadmap

## Phase 1 — Faisabilité
- [x] Environnement local, source et interfaces Orca/Codex étudiés.
- [x] Inventaire de plusieurs agents terminal réels.
- [x] Classification des états bruts, résultats explicites et cas non confirmés.
- [x] Navigation CLI terminal aller-retour, deux workspaces distincts.
- [ ] Vérifier une vraie question, une approbation humaine et une erreur (aucune simulation présentée comme preuve).
- [ ] Validation Chat natif et navigation dans les espaces macOS.

## Phase 2 — MVP
- [x] App Swift native, barre de menus, inventaire local.
- [x] Notifications système, préférences par événement, déduplication persistante.
- [x] Navigation terminal avec contrôle de session et d'activation ; erreurs conservant l'alerte.
- [x] Mode démo séparé, vérifications automatisées, génération d'un .app signé ad hoc.
- [ ] Validation navigation depuis UI et notification macOS de bout en bout, y compris fenêtre minimisée.
- [ ] Validation état de connexion à la fermeture/redémarrage Orca.

## Phase 3 — Notch
- [x] Première interface compacte/déployée, palette, groupes, écran à encoche et fallback barre de menus.
- [x] Choix de l'écran : MacBook avec encoche ou écran principal, avec mode flottant sans encoche.
- [ ] Survol, épinglage, animations respectant réduire les animations, ajustement des dimensions.

## Phase 4 — Avancé
- [ ] Passerelle événementielle plugin ou ajout upstream (installation avec accord).
- [ ] Approfondir les réglages : auto-lancement, sons, bannières, sourdine.
- [ ] Questions et réponses structurées, approbations manuelles uniquement après validation d'un contrat stable.

## Phase 5 — Finalisation
- [ ] Tests intégration complets et benchmark CPU/mémoire sur une journée.
- [ ] Signature Developer ID/notarisation et DMG éventuel.
