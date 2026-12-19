---
name: feature
description: Build a new feature in the INNOMINATE addon end to end - in plan mode, ask design questions, present the design and get the go-ahead before any code; then build on a new feature branch, check, push and open a PR, and say what to check in game. Use whenever the user asks to build, add or extend something new (a tab, command, option, sync, UI element, behaviour), whether or not they say "feature" or run /feature.
---

# Feature

Takes a request for something new (from the user's message) and builds it.
Not for bugs: those follow the `bugfix` skill.

## Golden rule: don't make the game slower

A feature must NOT worsen the addon's performance: the game must not run
slower for players, above all while the addon window is closed. With the
window closed a feature may do no work beyond what it strictly needs: no
new `OnUpdate`, ticker or polling timer, no handler on a frequent event
(combat log, `UNIT_*`, bag or loot updates) doing more than a cheap check,
no roster or saved-data scans, no extra addon-message traffic, no work in
combat. Work for a tab happens when that tab is shown. If a feature cannot
be built within this rule, say so in the design and let the user decide.

No code is written before step 5. Steps 1-4 happen in plan mode.

## 1. Enter plan mode

Enter plan mode (`EnterPlanMode`) before reading code or designing.

## 2. Read the code it touches

- Find the feature folder it belongs to and the code it builds on. Reuse
  existing helpers instead of writing new ones.
- Check what it shares with other clients: addon messages (wire format)
  and saved data. Guild members run older versions, so a change there must
  not break them or their data.
- If something that already exists does what was asked, say so and stop.

## 3. Ask design questions

Ask the user the design questions whose answers change what gets built
(`AskUserQuestion`): who can use it (ranks), where it shows, what it does
in edge cases, whether it syncs between players, and any choice between
readings of the request. Offer concrete options, a recommended one first.
Don't ask what the code or CLAUDE.md already answers. Wait for the answers.

## 4. Present the design and get the go-ahead

Present the plan (`ExitPlanMode`):

- **Feature:** what players or officers can now do, and where in game.
- **Design:** the decisions, including the user's answers.
- **Changes:** which files, and any new file (with its `.toc` entry).
- **Shared data:** new or changed messages or saved data, and how older
  clients cope; or "none".
- **Performance:** what runs when, and what it costs with the window
  closed and in combat (should be nothing or a cheap check).
- **Not doing:** what stays out of scope.

Ask for the go-ahead to build. If the user comments, revise and present
it again. Don't start building without an explicit go-ahead.

## 5. Build on a new feature branch

- Always create a new branch from an up-to-date `origin/main`
  (`feature-<short-name>`); never build a feature on `main`.
- Build only what the plan says; follow the coding principles in
  `CLAUDE.md`. Nothing for "later", no options nobody asked for.
- New file: in its feature's folder and in `Innominate.toc`, in load order.
- Visible text goes through `L[...]` with the Polish (no diacritics) in
  `Locales/pl/Polski.lua`.
- New UI looks like the closest existing tab and reuses its widgets
  (cards, pills, role icons, coloured states: Raid Signups for anything
  with signups), so players see the state at a glance. A plain list of
  text is not a finished screen.
- Full edition: raid features stay; don't add LITE-only paths.
- Update README.md if commands or user-facing features change.

## 6. Check

- Syntax-check every changed Lua file with a Lua parser (no Lua interpreter
  is installed).
- Compare the globals each changed file reads before and after (luaparse
  with `scope: true`): an unexpected new global is a typo or a missing
  definition.
- Every new `L[...]` key has its Polish entry.
- Check the golden rule in the diff: list every new event handler, timer,
  `OnUpdate`, hook and addon message, and what each does with the window
  closed. Anything beyond a cheap check is a fix before the PR, or a
  question to the user.

## 7. Push, open a PR and report

- Commit with a message that says what the feature is and why, push the
  branch and open a PR to `main`. Don't merge it.
- Report: the PR link, any deviation from the plan, and **what to check in
  game**, step by step: where to find it, what to click, what should
  happen, including with an older client in the group if shared data
  changed, and how to measure it with `/inno perf` if it does any work
  outside its tab. It can't be tested from here, so say so.
