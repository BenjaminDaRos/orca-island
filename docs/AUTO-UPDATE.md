# Garder l'app à jour automatiquement (optionnel)

Pas fourni par le projet : un script personnel qui installe la dernière `main` toutes les heures, pour toujours tester la version la plus récente sans y penser. À copier et adapter.

## Ce qu'il fait
- Récupère `origin/main` ; si son commit est plus récent que celui installé (`OrcaBuild` dans l'Info.plist de l'app), compile et réinstalle dans `~/Applications`, puis relance l'app.
- Ne remplace **jamais** une branche de test installée à la main (`scripts/install.sh ma-branche`) : rien ne se passe tant que vous n'êtes pas revenu à la production avec `scripts/install.sh`.
- N'utilise pas `scripts/install.sh`, car celui-ci préfère la branche `main` **locale**, qui peut être en retard : le script compile directement `origin/main` dans un worktree jetable (`~/.cache/orca-island-update`).
- Une mise à jour arrête puis relance l'app : l'Island se ferme brièvement.

## Installation
1. Enregistrer le script ci-dessous dans `~/.local/bin/orca-island-auto-update`, puis `chmod +x ~/.local/bin/orca-island-auto-update`.
2. Adapter la ligne `repo=` vers votre clone.
3. `orca-island-auto-update enable` : crée un agent launchd (`~/Library/LaunchAgents/local.orcaisland.autoupdate.plist`) qui s'exécute toutes les heures et à l'ouverture de session. Journal : `~/Library/Logs/orca-island-update.log`.

Commandes : `orca-island-auto-update` (mettre à jour maintenant), `enable`, `disable` (supprime l'agent).

Prérequis : le clone doit avoir un remote `origin` accessible et les outils de compilation Swift installés.

## Script
```bash
#!/bin/bash
# Personnel : garde l'Orca Island installé sur la dernière origin/main. Toutes les heures via launchd.
#   orca-island-auto-update          met à jour si main a avancé
#   orca-island-auto-update enable   active la vérification horaire
#   orca-island-auto-update disable  la désactive
# Une branche de test installée à la main n'est jamais remplacée.
set -euo pipefail
repo=~/orca/orca-island   # à adapter : chemin de votre clone
src=~/.cache/orca-island-update
label=local.orcaisland.autoupdate
agent=~/Library/LaunchAgents/$label.plist
case "${1:-run}" in
enable)
  mkdir -p ~/Library/LaunchAgents ~/Library/Logs
  cat > "$agent" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>$HOME/.local/bin/orca-island-auto-update</string></array>
<key>EnvironmentVariables</key><dict><key>PATH</key><string>/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin</string></dict>
<key>StartInterval</key><integer>3600</integer>
<key>RunAtLoad</key><true/>
<key>StandardOutPath</key><string>$HOME/Library/Logs/orca-island-update.log</string>
<key>StandardErrorPath</key><string>$HOME/Library/Logs/orca-island-update.log</string>
</dict></plist>
PLIST
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$agent"
  echo "activé (toutes les heures), journal : ~/Library/Logs/orca-island-update.log" ;;
disable)
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  rm -f "$agent"; echo "désactivé" ;;
run)
  git -C "$repo" fetch -q origin
  latest="$(git -C "$repo" rev-parse --short origin/main)"
  info=~/Applications/"Orca Island.app"/Contents/Info.plist
  ref="$(/usr/libexec/PlistBuddy -c 'Print :OrcaRef' "$info" 2>/dev/null || echo none)"
  build="$(/usr/libexec/PlistBuddy -c 'Print :OrcaBuild' "$info" 2>/dev/null || echo none)"
  if [ "$ref" != main ] && [ "$ref" != none ]; then echo "$(date '+%F %T') branche de test ($ref), rien à faire"; exit 0; fi
  if [[ "$build" == *"· $latest" ]]; then echo "$(date '+%F %T') déjà à jour ($latest)"; exit 0; fi
  echo "$(date '+%F %T') mise à jour vers $latest"
  git -C "$repo" worktree remove --force "$src" 2>/dev/null || true
  git -C "$repo" worktree add -f --detach "$src" origin/main >/dev/null
  ORCA_REF=main "$src/scripts/build.sh" >/dev/null
  pkill -x OrcaIsland || true
  rm -rf ~/Applications/"Orca Island.app"
  cp -R "$src/dist/Orca Island.app" ~/Applications/
  open ~/Applications/"Orca Island.app"
  echo "installé : main · $latest" ;;
*) echo "usage: $0 [run|enable|disable]" >&2; exit 1 ;;
esac
```
