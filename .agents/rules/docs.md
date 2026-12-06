---
path: docs/**
---

# Docs (`docs/**`)

## P0

- **Language**: documentation is written in English; field names, code identifiers, third-party product names, protocol names and commands stay as they are, and Simplified Chinese appears only where a page quotes player-visible text.

## P1

- Images, logos, screenshots and design assets are handled by the visual asset protection rules; nothing from a game's `game/art/licensed/` is copied into `docs/`.

## Documents and commands

- `docs/RELEASE.md`
- `docs/LOCALIZATION.md`
- `docs/AUDIO.md`
- `docs/ENGINE_UPGRADES.md`
- `docs/LICENSED_ASSETS.md`
- `docs/SUPPORT.md`
- `docs/OFFICIAL_DOCS.md`

There is no documentation build. A page that states a command, a path or a behaviour is checked against the tool or file it names:

```
git diff --check
node tools/validate_rules.js --strict
node tools/validate.js
```

`node tools/validate_rules.js --strict` is the Agent rules check and matters when a page is referenced from `AGENTS.md` or `.agents/`; `node tools/validate.js` is needed only when the documentation change accompanies a change it verifies.
