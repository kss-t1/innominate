# INNOMINATE - instructions for Claude

INNOMINATE is a World of Warcraft: Forever addon for a Polish guild of several
hundred players. We took over development from the previous developer; no
more code will come from them.

## Scope

- Build only what you are asked to build. No extra branches, tooling,
  automation or "prep for later" without asking first.
- If you have a genuinely good idea for something to build, mention it briefly
  and ask before implementing it. Do this rarely: usually just do the task.

## Git workflow

- Work directly on `main` (there is no `master`).
- After each task you are asked to do, create a commit and push it to `main`.
- Only when explicitly asked for a pull request: create a branch and open a PR
  instead of pushing to `main`.
- New features and bug fixes always go on a new branch with a PR (the
  `feature` and `bugfix` skills), never straight to `main`.

## Shared instructions

- All Claude instructions live in Markdown files committed to this repo
  (this file, or other `CLAUDE.md` files), so every developer shares them.
  Commit any new or changed instructions unless told explicitly not to.
- After any correction from the user, update the right section of this file
  in the same response. Also record a non-obvious trap you only got past by
  trial and error. No separate lessons file: these files are the record.
- Record the rule itself, not how it was arrived at; keep entries short.

## Coding principles

- **Think before coding.** State assumptions; if unsure, ask. If a request
  has more than one reading, present them rather than picking one silently.
  If a simpler approach exists, say so.
- **Simplicity first.** No features beyond what was asked, no abstractions
  for single-use code, no error handling for impossible cases. If 200 lines
  could be 50, rewrite it.
- **Surgical changes.** Don't "improve" adjacent code, comments or
  formatting; match the existing style. Every changed line traces to the
  request. Remove only what your own change made unused; mention other dead
  code instead of removing it.
- **Comment sparingly.** A comment must say something the code cannot (a
  trap, an ordering that matters, a deliberate omission). Never restate the
  code or narrate how it was written. The inherited code's long narrative
  comments are not a style to copy.
- **Apply agreed change lists exactly.** Do each item as agreed or stop and
  ask. Call out every deviation, omission or judgment call in the same
  message that delivers the work.

## Safety and evidence

- **Test the predicate before a destructive action.** Before deleting or
  removing by a pattern (glob, regex, list), run it against real files and
  check one it must keep and one it must remove. Treat "make sure not to",
  "don't remove" as hard boundaries.
- **Verify before trusting.** Don't take bug reports or "potential issues"
  at face value: read the code and confirm or refute them. Never guess root
  causes; back each hypothesis with evidence before proposing a fix.
- **Fetch before stating repo state.** Before reporting versions, releases
  or what is merged, `git fetch` and read `origin/main`: local `main` may
  be behind.

## Fixing bugs

Follow the `bugfix` skill (`.claude/skills/bugfix/SKILL.md`) for every bug fix.

## Building features

Follow the `feature` skill (`.claude/skills/feature/SKILL.md`) whenever
someone asks to build something new, whether or not they say "feature".
Design comes first, in plan mode: ask the user design questions, present the
design, and build only after an explicit go-ahead. Golden rule: a feature
must not make the game run slower, above all while the addon window is
closed; the `review` skill checks it too. New screens follow the look of the
closest existing tab (Raid Signups for signups), not plain text lists.

## Reviewing PRs

"review <PR>" and "review loop <PR>" mean the `review` skill
(`.claude/skills/review/SKILL.md`), not the built-in `/code-review`. If a
command is unfamiliar, ask instead of guessing.

## Communication

- Be terse.
- Never ask the user to run a command you can run yourself.
- Before reporting something as a problem or asking the user to act,
  re-check it is still the case.
- End a task with a short summary: what was done, and what is still open.

## Project

- We develop the **full** edition (`ns.LITE = false`, raid modules included),
  not LITE. Don't strip raid features or add LITE-only paths. Keep the
  `ns.LITE` flag and its code paths for now (we may remove them later).
- The addon is shown in Polish without diacritics (the Forever client's fonts
  lack them). Visible text goes through `L["English key"]` with the Polish in
  `Locales/pl/Polski.lua`; don't hard-code display strings. A key already in
  `Polski.lua` keeps its Polish: if you need different text, pick another
  key. Adding a language is described in the header of `Locales/Locale.lua`.
- No changelog files in the repo. Releases are git tags `vX.Y.Z` (matching
  `## Version:` in `Innominate.toc`); the annotated tag message is the
  changelog, and `.github/workflows/release.yml` builds the ZIP bundle and the
  GitHub release from it. See README.md, "Wydanie". Release only when asked.
- Release notes are for players, in Polish: a few short bullets of the
  significant changes they will notice, plus brief install steps. No
  technical details, no internal or removed-unused parts, no list of
  features players already know.
- Create the tag with `git tag -a --cleanup=verbatim -F notes.md`: by
  default git drops every line starting with `#`, so `## ` headings vanish
  from the release notes.
- A developer without GitHub sends the addon as a zip (a copy of our
  release plus their changes). To merge it: diff each file against the repo
  ignoring line endings, copy only the files whose content differs and the
  new ones (never delete repo-only files such as this one), run the checks
  below, and commit it as one commit. Keep its `## Version:` in that commit.
- Players install from CurseForge (another developer uploads there), not
  from our GitHub tags: compatibility with "older clients" means the
  version on CurseForge (check it), not every tag we made. The project is
  "Innominate Zakon" (curseforge.com/wow/addons/innominate-zakon); the
  `/wow/addons/innominate` page is a different, unused project.
- Release numbers follow our own tags (`vX.Y.Z`, semver from the last
  tag), never the zip developer's numbering or `-beta` suffixes.
- The latest release is v1.14.1. The next release bumps `## Version:` in
  `Innominate.toc`; its notes cover the changes since the previous tag.
- Code lives in feature folders (`Core/`, `UI/`, `Data/`, `Raids/`,
  `Distribution/`, `Professions/`, `Guild/`, `Finder/`), a feature's logic and its tab
  together. `Innominate.toc` lists every file in load order: a new file goes
  in its feature's folder and into the `.toc` (a missing entry silently
  doesn't load in game).
- Normal play must never need a slash command: raid leaders don't know the
  addon in depth, so it recovers by itself or offers a visible button.
  Commands are for developers testing and diagnosing.
- The loot distribution (`Distribution/`) was poorly designed by the previous
  developer. Question its design decisions instead of treating them as
  intended, and say so when one causes friction.
- Keep README.md up to date when commands or user-facing features change.
- Don't add per-version notes or readme `.txt` files.
- There is no Lua interpreter installed; check syntax with a Lua parser
  (e.g. the `luaparse` npm package) before committing. Nothing can be tested
  in game from here: say so when reporting.
- When deleting code, search for remaining uses with comments stripped (a
  name in a comment is not a use), and compare the globals each file reads
  before and after (luaparse with `scope: true`): a new global is a call to
  something deleted.
