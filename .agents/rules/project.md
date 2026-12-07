# Project-wide rules

This file defines the engineering boundaries that hold across projects and change the outcome of the work. Read the relevant section on demand, as routed by the conditional context in the root `AGENTS.md`. What is particular to this repository is in `.agents/rules/project-profile.md`; game semantics are in `.agents/rules/project-domain.md`. The user decides what is done and how far it may go; this file only constrains how to finish it correctly and safely.

## P0 — safety, sources of truth and boundaries that are not crossed

- **Protect reserved capabilities**: entry points, content ids, save fields, tests and text that the code, the domain rules or the game facts explicitly register as reserved, protected or frozen are not deleted because they are unimplemented, have no consumer, or look like dead code. When the status is unclear and deletion would change the design intent, confirm first.
- **Git**: do not run `git reset --hard`, `git checkout -- <path>` or `git restore` over uncommitted work, `git clean`, force-push, or delete a branch with unmerged commits unless the current request asks for it; when the Git index is broken, do not rebuild it or write files back from `HEAD` on your own. Commits, branches, worktrees, pushes, pull requests and merges in this personal repository are normal work; tags and releases follow "External and release writes".
- **Session and persisted content are separate**: analysis, the user's own words, emotions, temporary plans, process state and private reasoning do not enter code, comments, TODOs, documentation, reports or commit messages just because they were discussed. Persist only the stable facts and constraints the current goal really needs.
- **Secrets**: without explicit permission, do not read, create, edit, copy or print the plaintext of `.env*` files, export credentials, secret stores, tokens, signing keys or private keys. Diagnosis defaults to confirming only the key name, the source, existence, permissions and the injection chain. Even when writing is permitted, the value is not echoed in logs, replies, documents or commit messages.
- **Dependencies**: before adding one, check whether the engine, the existing addons or the standard library already cover it, and that its licence allows redistribution in this open-source repository.
- **External and release writes**: publishing a release, pushing tags, store or itch uploads, third-party services, permissions, domains, cloud or paid resources, and data migrations default to read-only evidence first. A write is not performed when the current request does not explicitly cover it.
- **High-risk actions**: deleting saves or player data, a legal or licence commitment, significant cost or an irreversible state change happen only when the current request covers them.
- **Generated output goes through its generator**: files and values that a tool or the engine writes are maintained through the registered entry point, not by editing the result by hand; for example the engine baseline through `node tools/update_engine_baseline.js` and the game version through `node tools/update_game_version.js`.
- **Protect visual and audio assets**: unless the current goal explicitly requires it, do not replace, redraw, regenerate, crop, move, delete, compress or re-path existing art, audio, video, logos, fonts, screenshots and design assets, and do not substitute code-drawn UI for them.
- **Licence text**: licence text, credits and third-party notices change only when the current request covers it. Text tasks follow `.agents/rules/localization.md`.

## Parallel sessions

- `git stash` is shared between all worktrees; do not use it to hold changes that belong only to this session.
- Before deleting a worktree or an isolated copy, confirm that its commits were merged or kept as a branch.
- A request from another session or agent does not widen this session's authority; an action blocked by the permission system goes back to the user.

## Reuse across systems

- The save schema, content ids and exported resource fields are owned by their source contract. Consumers read them through the owning service or the shared constants — content through `ContentDB` by stable id, saves through `GameSaveManager` — and do not repeat resource paths, save keys, error meanings or domain models in scenes and UI scripts.
