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
  not LITE. Don't strip raid features or add LITE-only paths; leftover LITE
  messages and comments are stale and may be cleaned up.
- Releases from the previous developer arrive as zips with an `Innominate/`
  subfolder. The repo keeps the addon files at its root, so flatten them.
- The addon is shown in Polish without diacritics (the Forever client's fonts
  lack them). Visible text goes through `L["English key"]` with the Polish in
  `Locales/pl/Polski.lua`; don't hard-code display strings. Adding a language is
  described in the header of `Locales/Locale.lua`.
- Record user-visible changes in `CHANGELOG.md` (Polish, no diacritics).
- There is no Lua interpreter installed; check syntax with a Lua parser
  (e.g. the `luaparse` npm package) before committing. Nothing can be tested
  in game from here: say so when reporting.
