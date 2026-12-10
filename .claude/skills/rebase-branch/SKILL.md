---
name: rebase-branch
description: Rebase la branche courante sur la dernière version de main, puis réinstalle l'app. À utiliser avant de tester, avant d'ouvrir ou de mettre à jour une PR, quand main a bougé, et quand l'utilisateur dit "rebase" ou "mets à jour la branche".
---

# Rebaser la branche sur main

1. Refuser si la branche courante est `main`. Si l'arbre n'est pas propre (`git status --short`), commiter ou demander quoi faire : ne jamais perdre de changements.
2. `git fetch origin`, puis `git rebase origin/main`.
3. Conflit : lire les fichiers en conflit, résoudre seulement si la bonne résolution est évidente (garder les deux intentions), sinon `git rebase --abort` et expliquer le conflit à l'utilisateur. Ne jamais écraser une des deux versions sans le dire.
4. Si la branche est empilée sur une autre PR (le corps de la PR dit « Dépend de la PR #N »), rebaser sur la branche de cette PR au lieu de `origin/main`.
5. Après le rebase : `swift run OrcaCoreTests`, `swift run OrcaFeatures`, `scripts/build.sh`. Si un test casse, le dire.
6. Enchaîner avec le skill `install-branch` pour que la machine ait la version rebasée.
7. Un rebase réécrit l'historique : la branche déjà poussée demande `git push --force-with-lease`. Ne pas le faire seul, demander explicitement à l'utilisateur, en nommant la branche.
