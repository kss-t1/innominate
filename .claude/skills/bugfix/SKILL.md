---
name: bugfix
description: Fix a bug in the INNOMINATE addon end to end - state it, find the root cause, plan, get approval, fix, commit and push to main, and say what to check in game. Use when the user reports a bug or runs /bugfix.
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

Wait for the user's go-ahead. If they comment, revise and show it again.

## 4. Fix

- Change only what the plan says; follow the coding principles in
  `CLAUDE.md`.
- Visible text goes through `L[...]` with the Polish in
  `Locales/pl/Polski.lua`.
- Syntax-check every changed Lua file with a Lua parser (no Lua interpreter
  is installed).
- Commit with a message that explains why, then push to `main`.

## 5. Report

- What the cause was and what changed (commit hash).
- **What to check in game**, step by step: the exact scenario that triggered
  the bug and what should happen now. The fix can't be tested from here, so
  say so.
