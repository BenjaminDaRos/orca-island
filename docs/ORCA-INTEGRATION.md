# Intégration Orca — faisabilité, 9 décembre 2026

## Environnement vérifié
macOS 15.5 ARM64, Swift 6.1.2 (Command Line Tools), Orca 1.4.300, Codex CLI 0.175.0.
CLI installée dans /usr/local/bin/orca, liée au binaire distribué dans Orca.app.
Bundle com.stablyai.orca, protocole daemon 73. Source publique inspectée : HEAD 580cad33fbc6e63d62173b4524ab3b38bc3371ab (différente du build installé 5349bf3dcba79cefa8b6edea4e8f5501b5971310 ; les tests locaux priment).

## Résultats réels
- `orca agent list --json --environment local` : 13 sessions Codex terminal, working et done, titres, workspace, ID Orca et paneKey.
- `orca agent show orca_session_id:<uuid> --json --environment local` résout les emplacements actuels ; aucun emplacement si fermé, plusieurs si dupliqué.
- `orca worktree ps --agent-wait --json --environment local` : inventaire plus riche, mainAgent.outcome, stateStartedAt, verdict activity, programStatus, agentWait. Des succès explicites et des fins non confirmées ont été observés. Aucun état d'attente réel dans l'échantillon.
- `orca terminal list --worktree path:<path> --json --environment local` retourne handle, tabId, leafId, worktreeId, connected.
- Navigation vers la conversation de développement : `orca terminal switch --terminal <handle> --json --environment local` a retourné focus.navigated=true et le tabId/worktreeId attendus. Pas encore de test de changement d'espace ou de deux panes différents.
- Depuis le sandbox Codex seulement, l'accès IPC échoue avec EPERM explicite ; les mêmes commandes autorisées en dehors du sandbox réussissent. Ne pas redémarrer Orca pour contourner cela.

## État et identité
Orca normalise déjà les hooks Codex, OSC de statut et états issus des transcriptions. Les quatre états bruts sont working, blocked, waiting, done. Les deux états d'attente ne distinguent pas à eux seuls permission/question. Utiliser une raison explicite, sinon afficher « Intervention (type inconnu) ». Un état done sans résultat n'est pas un succès. Le verdict activity distingue idle, failed, unconfirmed et unverifiable. Ne jamais interpréter la sortie terminal en Island ; ne pas lire les secrets ni les logs Codex.
Identité : Orca session ID + paneKey (conversation pouvant être ouverte plusieurs fois), workspace/host. Le handle est éphémère et doit être résolu à chaque clic. Vérifier le résultat navigated et les identifiants ; sinon conserver l'événement non consulté. Aucun fallback par titre.

## Chat natif vs Terminal
Terminal : processus Codex TUI supervisé par Orca et corrélé via paneKey tab:leaf, hooks lifecycle. Chat : état structuré et demandes courantes détenus par Orca, identité de conversation et non nécessairement celle du tab. Le code contient RPC interne agentSession.reveal et status-feed, mais aucune commande chat focus documentée dans la CLI installée. Ne pas utiliser un RPC privé comme contrat public ; aucune session Chat réelle observée. L'adaptateur doit refuser la navigation non validée. Un ajout CLI upstream agent focus avec confirmation native serait préférable au scraping.

## Alternatives et prochaine validation
- Codex app-server expose des événements structurés, demandes d'approbation et questions au client propriétaire ; démarrer un deuxième serveur ne donne pas automatiquement accès aux sessions détenues par Orca.
- Hooks SessionStart, UserPromptSubmit, PermissionRequest, Pre/PostToolUse, Stop, Interrupt et subagents : utiles si intégration manquante mais ne suffisent pas seuls (revue automatique, Stop absent pour certains échecs). Orca a déjà cette logique. Ne pas modifier hooks/config existants.
- Plugin Orca : host API agents.list, workspace.list, agent.status.changed, terminal.focus. Un trusted-worker est nécessaire pour recevoir des événements ; les événements documentés concernent les panes terminal. Une passerelle locale nécessite une installation approuvée et une validation sur la version locale ; pas installée.
- Le scheme orca:// est déclaré ; pas de deep link public générique vers une session démontré. Pas de scraping ni de coordonnées.
- MVP : CLI locale, polling séquentiel modéré comme compromis sans modification d'installation. Évoluer vers un plugin événementiel après validation et accord.

## Références
- https://github.com/stablyai/orca
- https://github.com/stablyai/orca/blob/main/docs/site/content/docs/cli/overview.mdx
- https://github.com/stablyai/orca/blob/main/docs/reference/plugin-host-api.md
- Source : src/cli/agents/agent-conversations.ts ; src/main/runtime/terminal/focus/focus-terminal.ts ; src/main/runtime/agent-conversations/agent-conversation-list.ts ; src/shared/worktree/catalog/runtime-worktree-contracts.ts ; src/shared/agent-status/presentation/agent-list-status.ts ; src/shared/agent-hook-listener/providers/codex/codex-events.ts ; src/shared/agent-session/view/chat-pane-address.ts.
- https://developers.openai.com/blog/codex-as-a-platform
- https://developers.openai.com/docs/hooks
- https://usecoral.app/ : référence fonctionnelle (attention, état, réponse depuis notch, retour aux agents). Island conserve son identité visuelle et n'utilise aucun asset de Coral.

## Validation complémentaire du MVP
- Sélecteurs `id:<worktree-id>` et `folder:<id>` validés sur deux workspaces.
- Test de navigation aller-retour entre un workspace dossier et le workspace Orca Island : les deux réponses ont confirmé navigated, tabId et worktreeId. La commande n'a envoyé aucun texte à un agent.
- Le bundle Swift a réellement fonctionné hors sandbox, a affiché « Orca connecté » et dix agents dans la notch via son inventaire CLI. Le décodeur Swift a ensuite décodé huit agents locaux en direct (les sessions avaient changé entre les deux mesures).
- Une tentative de clic sur un agent de yoga dans l'interface n'a pas donné de preuve indépendante de navigation : la session a ensuite disparu de l'inventaire. La validation du clic de bout en bout reste ouverte. Le code ne marque un événement comme lu qu'après vérification de la réponse Orca, nouvelle résolution de la session et activation constatée de l'application principale.
- Une mesure ponctuelle du processus Island au repos : 0,0 % CPU, RSS 58 720 KiB (~57 MiB). Ne pas assimiler à une mesure d'autonomie ; le coût des subprocess CLI, l'activité moyenne et la mémoire dans la durée restent à mesurer.

## Fermeture d'une conversation terminal (11 décembre 2026)
- La CLI installée documente `orca terminal close --terminal <handle>` pour une seule pane/session ; les options `--tab` et `--all` ne sont jamais utilisées pour fermer une conversation dans Island.
- Vérification sur un terminal temporaire fictif créé pour le test : la réponse JSON contenait `ok: true` et `result.close` avec le handle, le tabId attendus et `ptyKilled: true`. Un nouvel inventaire terminal, non tronqué, a confirmé l'absence du handle. Aucun agent existant n'a été fermé.
- Island résout à nouveau le session ID, le workspace, la pane et le handle local avant la commande et ne confirme la fermeture qu'avec les identifiants attendus et `ptyKilled: true`. Pas de fallback par titre, onglet ou workspace.
- `orca chat --help` ne propose que `rename` et `orca agent --help` ne propose pas de fermeture ; cette fonctionnalité est donc réservée aux terminaux.
- Vérification complémentaire : deux panes temporaires distinctes dans le même onglet. La fermeture du second handle a renvoyé le reçu attendu ; un nouvel inventaire non tronqué a confirmé que le premier handle était toujours présent et que le second avait disparu. Les deux panes de test ont ensuite été nettoyées. Island exige désormais également la disparition du handle et de la pane dans un inventaire frais avant d'afficher la confirmation.

## Synchronisation des conversations lues (11 décembre 2026)
- Un inventaire local non tronqué de `orca worktree ps --agent-wait` a confirmé que `activity.unread` contient des valeurs booléennes explicites (vrai et faux), y compris pour des agents en cours de travail. Aucun contenu de conversation n’a été conservé.
- Island utilise désormais ce champ à chaque inventaire, plutôt que seulement lors de la détection d’un nouvel événement. Un état lu retire le badge et la notification macOS correspondante ; un état non lu les réactive selon les réglages habituels. Une valeur absente ou nulle conserve le mécanisme local d’acquittement. Le suivi des demandes d’intervention reste indépendant.
- Les tests reproduisent le passage de non lu à lu, puis de nouveau non lu, sans changer l’identité ni la date de l’événement, et vérifient aussi la réconciliation après redémarrage.
