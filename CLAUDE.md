# INNOMINATE - instructions for Claude

INNOMINATE is a World of Warcraft: Forever addon for a Polish guild of several
hundred players. We took over development from the previous developer.

## Git workflow

- Work directly on `main` (there is no `master`).
- After each task you are asked to do, create a commit and push it to `main`.
- Only when explicitly asked for a pull request: create a branch and open a PR
  instead of pushing to `main`.

## Shared instructions

- All Claude instructions live in Markdown files committed to this repo
  (this file, or other `CLAUDE.md` files), so every developer shares them.
  Commit any new or changed instructions unless told explicitly not to.

## Project

- We develop the **full** edition (`ns.LITE = false`, raid modules included),
  not LITE. Don't strip raid features or add LITE-only paths. Keep the
  `ns.LITE` flag and its code paths for now (we may remove them later).
- Releases from the previous developer arrive as zips with an `Innominate/`
  subfolder. The repo keeps the addon files at its root, so flatten them.
- The addon is shown in Polish without diacritics (the Forever client's fonts
  lack them). Visible text goes through `L["English key"]` with the Polish in
  `Locales/pl/Polski.lua`; don't hard-code display strings. Adding a language is
  described in the header of `Locales/Locale.lua`.
- No changelog files in the repo. Releases are git tags `vX.Y.Z` (matching
  `## Version:` in `Innominate.toc`); the annotated tag message is the
  changelog, and `.github/workflows/release.yml` builds the ZIP bundle and the
  GitHub release from it. See README.md, "Wydanie". Release only when asked.
- The version in progress is 1.11.15 (not released yet). It will be the first
  release made this way: don't bump the version for it. Its release notes are
  written from the git history since the 1.11.3 import (commit 5af6e61).
- New zips from the previous developer: never create or push extra branches
  for them. Build the previous zip's files and the new zip's files (both without
  the `.txt` files) in a scratch folder outside the repo, diff them, and apply
  that diff to `main` with a 3-way merge so our cleanups stay. Commit and push
  to `main` only. Then re-check the new code for the cleanups
  (no Spanish, no LITE messages, labels through L[], README commands).
- Keep README.md up to date when commands or user-facing features change.
- Don't add per-version notes or readme `.txt` files.
- There is no Lua interpreter installed; check syntax with a Lua parser
  (e.g. the `luaparse` npm package) before committing. Nothing can be tested
  in game from here: say so when reporting.
