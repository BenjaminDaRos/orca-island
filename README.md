# Orca Island

Application macOS native, locale et sans compte, pour suivre les agents Codex d'Orca.
Version 0.1 : socle MVP, barre de menus, inventaire réel, notifications et navigation terminal.

## Compiler et lancer

Prérequis : macOS 15+, Swift 6 et Command Line Tools, Orca 1.4.300 testé.
```sh
swift run OrcaCoreTests
./scripts/build.sh
open "dist/Orca Island.app"
```
L'application est signée ad hoc pour usage local. Aucun changement n'est apporté à Orca ou à Codex. L'icône se trouve dans la barre de menus (pas dans le Dock). Dans les réglages, autoriser les notifications si souhaité ; le mode démonstration est clairement identifié et ne contacte pas Orca.

La navigation passe par le CLI officiel : elle n'est confirmée que si Orca accuse réception du retour vers la pane et si macOS permet d'activer Orca. Les Chat natifs et les panes endormies ne sont pas encore navigables ; l'application indique que l'ouverture exacte n'est pas confirmée. Les conversations non lues sont signalées en orange dans la liste et par un compteur pulsant dans la barre compacte (immobile si macOS réduit les animations). Lorsque la CLI d’Orca fournit l’état lu/non lu, Island le synchronise à chaque inventaire (y compris après un redémarrage) : lire une conversation directement dans Orca ou depuis Island efface son badge et sa notification macOS dès le prochain état « lu » confirmé. Une conversation redevenue non lue est de nouveau signalée. Si Orca ne fournit pas cet état, la sélection acquitte localement l’événement affiché, indépendamment du résultat de la navigation. Les demandes d’intervention et les erreurs restent visibles même lorsqu’elles sont lues.

Pour fermer une conversation terminal dans Orca, utiliser la croix à droite de sa ligne ou un clic molette sur la ligne. Une confirmation « Oui / Non » avertit que l’agent peut être interrompu ; cocher « Ne plus demander de confirmation » puis choisir Oui mémorise le choix. Il est réversible dans les réglages d’Orca Island. Seule la pane exacte est fermée (ni l’onglet entier, ni le workspace) ; les chats natifs ne sont pas pris en charge par la commande de fermeture de cette version de la CLI. Le clic molette est annulé si la ligne sous le pointeur change entre l’appui et le relâchement. Le clic gauche et la croix utilisent des boutons SwiftUI natifs, sans interception de leurs événements. La fermeture est asynchrone, et sa confirmation exige aussi la disparition de la pane dans un inventaire Orca frais. Le mode démonstration simule la fermeture sans contacter Orca ; il peut aussi être lancé avec `open "dist/Orca Island.app" --args --demo` lorsque l’application est arrêtée.

## Installer sur ce Mac
```sh
scripts/install.sh            # production : branche main
scripts/install.sh ma-branche # tester une branche (locale ou origin)
```
Le script compile dans un worktree jetable, copie l'app dans `~/Applications` et la relance. Relancer sans argument revient à la production.

## Documentation
- [Architecture](ARCHITECTURE.md)
- [Faisabilité et preuves](docs/ORCA-INTEGRATION.md)
- [Roadmap](ROADMAP.md)
- [Mise à jour automatique toutes les heures (optionnel)](docs/AUTO-UPDATE.md)

## Confidentialité
Aucun service distant, pas d'accès aux fichiers de conversation, pas de télémétrie. Le CLI Orca renvoie des métadonnées et des extraits de conversations ; seuls les champs nécessaires à l'affichage sont décodés. Les identifiants d'événements sont stockés localement pour dédupliquer les notifications.

## État de la version
La plateforme terminal est validée au niveau CLI (inventaire et navigation aller-retour entre workspaces).
Le panneau utilise la géométrie native de l’écran et des indicateurs compacts ; clic pour déployer/replier. Le menu et les réglages permettent de choisir le MacBook avec encoche ou l’écran principal macOS. Sur un écran sans encoche, l’Island se place au centre du bord supérieur de l’écran.
La mise à jour s'effectue toutes les 5 secondes si connecté (15 secondes en cas d'échec), sans polling concurrent. La future passerelle événementielle Orca remplacera ce compromis après validation et consentement.
Les fonctionnalités avancées (Chat natif, réponses, approbations directes, hover/pin, sons personnalisés, démarrage automatique, optimisation longue durée) restent sur la roadmap. Ne pas considérer cette version comme une intégration exhaustive.
