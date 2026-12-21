# Newer World | Start here

Evan owns design decisions and playtest approval. Claude Code has written most of the game. Astra is Evan's name for the Codex collaborator who built art kits and Godot previews. Expanding Astra's role to full features is a proposal. Check who owns the current task before editing shared systems.

1. Read CLAUDE.md and PROGRESS.md first. Use PROGRESS sections 3, 4 and the latest entries in 6 to find the active goal, blockers and hand checks. Follow the current checkout over any dated snapshot.
2. Run `git status -sb` and `git log -3 --oneline`. Verify the base branch and preserve local work. A branch commit alone proves neither a merge nor playtest approval.
3. Open [the continuity guide](docs/continuity/README.md). For art work, check the delivery ledger before importing anything.
4. Work toward one testable goal per development session. Keep outcomes server-authoritative, tuning in commented data/*.cfg entries with units, and SQL inside Persistence. Keep names, art and UI original.
5. Follow CLAUDE.md for tests. Before a code commit run unit, standard smoke and party smoke tests. Report failures and missing manual checks. Log development sessions in PROGRESS.md section 6 and update sections 3 and 4. Keep the continuity ledger current when ownership or delivery changes.

For Claude cloud handoffs keep each ZIP strictly below 30,000,000 bytes. Prefer one integration ZIP with original runtime assets intact. If necessary split into clearly labelled parts with extraction instructions. Verify exact byte size and integrity of every ZIP before sharing.
