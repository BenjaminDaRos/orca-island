---
name: pr-screenshot
description: Capture la fonctionnalité en cours dans l'app et l'ajoute en image dans la description de la PR (section "Captures"). À utiliser à chaque ouverture ou mise à jour d'une PR dont le changement est visible, et quand l'utilisateur dit "screenshot", "capture", "mets une image dans la PR".
---

# Screenshot de la feature dans la PR

Faire la capture **avant** de créer la PR si possible, pour que le corps contienne l'image dès le départ. Un changement sans effet visible (script, logique pure) : écrire « Pas de capture : changement non visuel » dans la PR et passer.

## 1. Installer la bonne version
Utiliser le skill `install-branch` : la capture doit venir de la branche de la PR (l'étiquette « Version de test » en haut des réglages le prouve).

## 2. Montrer la feature
Ouvrir la fenêtre concernée (réglages via le menu de la barre, ou l'Island). Faire défiler pour que le titre de la section soit visible. Pour l'Island, passer en **mode démonstration** : jamais de vrais titres de conversation ni de données personnelles dans une capture publiée.

## 3. Capturer la fenêtre, pas l'écran
`screencapture -R` vise des coordonnées globales et a déjà capturé le terminal sur un autre écran. Utiliser l'identifiant de la fenêtre :

```bash
cat > $SCRATCH/wid.swift <<'S'
import CoreGraphics
for w in (CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as! [[String: Any]]) where (w["kCGWindowOwnerName"] as? String)?.contains("Orca") == true {
    print(w["kCGWindowNumber"]!, w["kCGWindowName"] ?? "")
}
S
swiftc -o $SCRATCH/wid $SCRATCH/wid.swift && $SCRATCH/wid      # repérer "Réglages Orca Island"
screencapture -x -o -l<ID> $SCRATCH/pr-<N>-<sujet>.png
```
`$SCRATCH` = le dossier temporaire de la session. **Lire l'image** (outil Read) avant de la publier : si elle montre autre chose que l'app (terminal, conversation, noms personnels), la supprimer et recommencer.

## 4. Héberger sur la branche `pr-assets`
Branche orpheline, pour ne rien ajouter à `main` :

```bash
git worktree add -q --detach $SCRATCH/assets HEAD && cd $SCRATCH/assets
git ls-remote --exit-code --heads origin pr-assets >/dev/null && { git fetch -q origin pr-assets && git checkout -q pr-assets; } \
  || { git checkout -q --orphan pr-assets && git rm -rqf .; }
cp $SCRATCH/pr-<N>-<sujet>.png . && git add . && git commit -q -m "assets: PR #<N> screenshot" && git push -q origin pr-assets
cd - && git worktree remove --force $SCRATCH/assets
```
Ne jamais pousser autre chose que l'image sur cette branche.

## 5. Ajouter l'image à la PR
Section placée avant « Tests », avec une phrase qui dit ce qu'on voit :

```markdown
## Captures
![Description](https://github.com/<owner>/<repo>/blob/pr-assets/pr-<N>-<sujet>.png?raw=true)

Ce que l'image montre, en une phrase.
```
Mettre à jour avec `gh pr view <N> --json body -q .body > body.md`, éditer, puis `gh pr edit <N> --body-file body.md`. Garder la ligne finale `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.

Dire à l'utilisateur que l'image n'est visible que pour les personnes connectées ayant accès au dépôt s'il est privé.
