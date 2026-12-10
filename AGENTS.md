# Conventions
Swift natif, macOS 15+, SwiftPM, aucune dépendance sans nécessité.
Séparer modèle métier et UI. Tester toute classification et résolution d'identité.
Ne jamais affirmer un état ou une navigation sans preuve Orca. Ne jamais approuver automatiquement.
Ne pas modifier Orca, ses hooks ou ses réglages sans accord explicite.
Ne pas conserver de transcript ni fixture contenant des données personnelles.

## Git et commits
- Respecter les Conventional Commits : `type(scope optionnel): description courte`, en anglais et à l'impératif. Utiliser notamment `feat`, `fix`, `docs`, `refactor`, `test`, `build`, `ci` ou `chore`. Exemple : `feat(island): add keyboard navigation`.
- Travailler sur une branche dédiée, jamais directement sur `main`. Avant de tester une branche de fonctionnalité, d'ouvrir ou de mettre à jour sa PR, récupérer les références distantes (`git fetch origin`) et rebaser sur `origin/main` (ou sur la branche parente si la PR en dépend).
- Préserver les changements locaux, ne commiter que les modifications relevant de la demande et ne résoudre les conflits que lorsque les intentions sont claires. En cas de doute, interrompre le rebase et demander une clarification. Ne jamais pousser de force sans accord explicite ; utiliser alors `--force-with-lease`.
- Ne pas pousser ni ouvrir de PR sans demande de l'utilisateur.

## Validation et installation locale
- Exécuter `swift run OrcaCoreTests`, `swift run OrcaFeatures` et `scripts/build.sh` après les changements et après tout rebase. Signaler les échecs et ne pas installer une version dont les contrôles échouent.
- Pour toute modification affectant l'application, installer la dernière version de la branche de travail après validation et commit, ainsi qu'après un rebase ou à la demande de l'utilisateur. Utiliser `scripts/install.sh "$(git branch --show-current)"`, qui installe le dernier commit (pas les changements non commités) et relance Orca Island. Préserver les changements hors périmètre ; ne pas installer pour une modification purement documentaire.
- Vérifier la branche et le commit installés à partir de la sortie du script et, si disponible, des métadonnées de version de l'application. Communiquer la version effectivement installée. Pour revenir à `main`, utiliser `scripts/install.sh` sans argument à la demande de l'utilisateur.

## Pull requests
Utiliser systématiquement les quatre sections suivantes, dans cet ordre, à l'ouverture et à la mise à jour d'une PR :

```markdown
## Demande
Contexte, besoin initial et résultat attendu.

## Ce que fait la PR
Résumé des modifications et de leur impact.

## Captures d'écran
Images de la fonctionnalité ou des modifications visuelles, avec une légende.

## Tests / Autres
Contrôles réellement exécutés et leurs résultats, vérifications manuelles, limites et points d'attention éventuels.
```

- Pour tout changement visible, capturer chaque nouvelle fonctionnalité ou modification significative depuis la version installée de la branche de la PR, avant son ouverture si possible. Actualiser les images si l'interface évolue pendant la review. Pour un changement non visuel, indiquer « Pas de capture : changement non visuel ».
- Utiliser le mode démonstration avec des données fictives. Capturer la fenêtre de l'application plutôt que l'écran entier (par exemple `screencapture -x -o -l<ID> <fichier.png>`). Vérifier visuellement chaque image avant de la publier ; ne jamais publier de conversation réelle, de données personnelles ou de contenu hors application.
- Si nécessaire, héberger uniquement les captures validées sur la branche dédiée `pr-assets`, sans modifier `main` ni ajouter les images à la branche de la PR. Les intégrer à la description avec des liens Markdown vers les images et une légende explicative. Ne pas publier de captures sans autorisation d'ouverture ou de mise à jour de la PR.
- Si une capture ou une vérification ne peut pas être réalisée, l'indiquer explicitement avec la raison ; ne jamais prétendre qu'un contrôle a été effectué.
