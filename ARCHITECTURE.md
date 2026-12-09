# Architecture

macOS 15 minimum, SwiftPM, SwiftUI + AppKit + UserNotifications, aucune dépendance externe.
- OrcaCore : contrats JSON minimaux, classification prudente, déduplication et résolution de navigation testables.
- OrcaIsland : service CLI asynchrone, modèle observable, menu bar, panneau flottant, notifications natives.
- Process local avec arguments séparés, environnement local explicite, délai maximal, aucune commande shell construite par interpolation. Aucun réseau distant.
- La connexion et les états sont distincts : sur échec, signaler la perte de preuve sans supprimer les alertes.
- Un échantillon initial ne doit pas créer un déluge de notifications historiques. Les transitions importantes suivantes déclenchent les alertes. Pas d'action d'approbation automatique.
- Le mode démo est séparé, aucune action réelle n'y est exécutée.
- App LSUIElement, sans Dock. La permission Notifications est facultative et demandée par action explicite. Pas d'accessibilité, d'enregistrement d'écran, ni accès complet au disque.
- Voir [faisabilité](docs/ORCA-INTEGRATION.md) pour les limites vérifiées.
