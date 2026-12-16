---
name: feature
description: Build a new feature in the INNOMINATE addon end to end - state it, read the code it touches, plan, get approval, build, check, commit and push to main, and say what to check in game. Use whenever the user asks to build, add or extend something new (a tab, command, option, sync, UI element, behaviour), whether or not they say "feature" or run /feature.
---

# Feature

Takes a request for something new (from the user's message) and builds it.
Not for bugs: those follow the `bugfix` skill.

## 1. State the feature

Write it in two lines and show them to the user:

```
Feature: <what players or officers can now do>
Where: <tab, command or moment in game where it shows>
```

If the request has more than one reading, list the readings and ask which.
If something else is unclear, ask ONE focused question.

## 2. Read the code it touches

- Find the feature folder it belongs to and the code it builds on. Reuse
  existing helpers instead of writing new ones.
- Check what it shares with other clients: addon messages (wire format)
  and saved data. Guild members run older versions, so a change there must
  not break them or their data.
- If something that already exists does what was asked, say so and stop.

## 3. Plan and get approval

Show the user a short plan:

- **What it does:** as the user will see it.
- **Changes:** which files, and any new file (with its `.toc` entry).
- **Shared data:** new or changed messages or saved data, and how older
  clients cope; or "none".
- **Not doing:** what stays out of scope.

Wait for the user's go-ahead. If they comment, revise and show it again.

## 4. Build

- Build only what the plan says; follow the coding principles in
  `CLAUDE.md`. Nothing for "later", no options nobody asked for.
- New file: in its feature's folder and in `Innominate.toc`, in load order.
- Visible text goes through `L[...]` with the Polish (no diacritics) in
  `Locales/pl/Polski.lua`.
- Full edition: raid features stay; don't add LITE-only paths.
- Update README.md if commands or user-facing features change.

## 5. Check

- Syntax-check every changed Lua file with a Lua parser (no Lua interpreter
  is installed).
- Compare the globals each changed file reads before and after (luaparse
  with `scope: true`): an unexpected new global is a typo or a missing
  definition.
- Every new `L[...]` key has its Polish entry.

## 6. Commit and report

- Commit with a message that says what the feature is and why, then push to
  `main` (a branch and PR only if the user asked for one).
- Report: what was built (commit hash), any deviation from the plan, and
  **what to check in game**, step by step: where to find it, what to click,
  what should happen, including with an older client in the group if shared
  data changed. It can't be tested from here, so say so.
