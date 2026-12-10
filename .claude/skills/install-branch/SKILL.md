---
name: install-branch
description: Installe la branche courante comme version de l'app sur la machine de l'utilisateur, pour qu'il teste toujours la dernière version. À utiliser dès qu'une branche est créée, qu'un commit y est ajouté, ou qu'elle est rebasée, et quand l'utilisateur dit "installe", "je veux tester".
---

# Installer la branche comme version de la machine

`scripts/install.sh <branche>` compile **le dernier commit de la branche** (pas l'arbre de travail), remplace `~/Applications/Orca Island.app` et relance l'app. Elle arrête l'instance en cours.

1. Vérifier l'arbre de travail : `git status --short`. S'il reste des changements non commités, les commiter d'abord (message `feat:`/`fix:`, avec la ligne Co-Authored-By de la session), sinon l'installation ne les contient pas.
2. Lancer les contrôles du projet : `swift run OrcaCoreTests` puis `swift run OrcaFeatures`. Ne pas installer si l'un échoue.
3. Installer : `scripts/install.sh "$(git branch --show-current)"`.
4. Vérifier : `plutil -p ~/Applications/"Orca Island.app"/Contents/Info.plist | grep OrcaBuild` doit montrer la branche et le commit attendus.
5. Dire à l'utilisateur quelle branche et quel commit sont installés.

Retour à la production : `scripts/install.sh` sans argument (installe `main`).
Ne rien pousser, ne pas ouvrir de PR sans demande.
