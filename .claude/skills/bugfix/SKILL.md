---
name: bugfix
description: Fix a bug in the INNOMINATE addon end to end - state it, find the root cause, plan, get approval, fix on a new branch, push and open a PR, and say what to check in game. Use when the user reports a bug or runs /bugfix.
---

# Bugfix

Takes a bug description (from the user's message, or from a report or error
already in the conversation) and fixes it.

## 1. State the bug

Write it in two lines and show them to the user:

```
Bug: <what goes wrong>
Repro: <how it shows in game: tab, command, character state>
```

If the bug is unclear, ask ONE focused question. Don't ask several.

## 2. Find the root cause

- Read the code paths involved and trace the exact failure path with concrete
  inputs (character names, realm suffix, roster state, settings).
- Find WHY it happens, not just where the symptom shows.
- Back the cause with evidence from the code. If two explanations fit, find
  out which one the code supports before going on.
- If the bug can't happen on the current code (already fixed, or the report
  doesn't match the code), say so and stop. No speculative or defensive
  fixes.

## 3. Plan and get approval

Show the user a short plan:

- **Root cause:** 1-2 sentences.
- **Fix:** what changes, in which files.
- **Why it is correct:** not just "it works".
- **Not changing:** what stays out of scope.

Wait for an explicit go-ahead before changing any code. A question, a
complaint or a new requirement is not one: answer it, revise the plan and
show it again. If the plan changes while fixing, stop and show it again.

## 4. Fix on a new branch

- Always create a new branch from an up-to-date `origin/main`
  (`bugfix-<short-name>`); never fix a bug on `main`.
- Change only what the plan says; follow the coding principles in
  `CLAUDE.md`.
- Visible text goes through `L[...]` with the Polish in
  `Locales/pl/Polski.lua`.
- Syntax-check every changed Lua file with a Lua parser (no Lua interpreter
  is installed).

## 5. Push, open a PR and report

- Commit with a message that explains why, push the branch and open a PR to
  `main`.
- Leave the PR open for review: end the report by offering
  `review loop <PR>` (the `review` skill) and wait. Don't start the review or
  merge the PR until the user says so.
- Report the PR link, what the cause was and what changed.
- **What to check in game**, step by step: the exact scenario that triggered
  the bug and what should happen now. The fix can't be tested from here, so
  say so.
