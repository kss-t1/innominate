---
name: review
description: Review a GitHub PR of the INNOMINATE repo and post the graded review as a PR comment. "review <PR>" reviews once; "review loop <PR>" reviews, fixes and repeats with a fresh reviewer until every grade is A- or better. Use when the user says "review" or "review loop" with a PR number or link.
---

# Review a pull request

- **One-shot:** `review 12`: review and post one graded comment.
- **Loop:** `review loop 12`: review, fix the findings, repeat until all
  grades are A- or better.

The PR is a number in `kss-t1/innominate` or a full GitHub link. With no
number, use the current branch's PR: `gh pr view --json number --jq .number`.

## One-shot review

1. Fetch the PR and its diff:
   ```bash
   gh pr view <N> --json title,body,baseRefName,headRefName,files,commits
   gh pr diff <N>
   ```
2. Read the changed files around the diff, not the diff alone, and the
   rules in `CLAUDE.md`.
3. Run the checks (no Lua interpreter is installed; see `CLAUDE.md`):
   - every changed `.lua` file parses with luaparse (Lua 5.1);
   - no file reads a global name it did not read on the base branch
     (luaparse with `scope: true`): a new one is usually a call to
     something deleted or renamed;
   - every file in `Innominate.toc` exists and every `.lua` file is in it;
   - visible text added goes through `L[...]` with a Polish entry;
   - **performance rule** (the golden rule in
     `.claude/skills/feature/SKILL.md`): the PR must not make the game run
     slower, above all while the addon window is closed. List every new or
     changed event handler, timer, ticker, `OnUpdate`, hook, scan and addon
     message, and what each costs with the window closed and in combat.
     Any work there beyond a cheap check is a finding of at least High
     severity.
4. Grade three axes, A+ to F:
   - **Correctness:** logic, load order (`Innominate.toc`), nil access,
     secret values (`ns.usable`), combat and messaging lockdown, and the
     sync protocol: a change to what an item encodes to changes digests and
     what older clients read (`Config.lua` header).
   - **Completeness:** the PR does what it says; README.md and `CLAUDE.md`
     updated where needed; the PR description is accurate.
   - **Quality:** the coding principles in `CLAUDE.md` (simplicity, surgical
     changes, sparse comments), dead code left behind, commit messages.
5. Post it as a PR **comment**, never in the PR body:
   ```bash
   gh pr comment <N> --body-file <file>
   ```

Format:

```
## PR review: <title>

| Correctness | Completeness | Quality |
|---|---|---|
| <grade> | <grade> | <grade> |

### Findings
- **<Severity>** `file.lua:123`: <what is wrong, and the concrete case
  where it goes wrong>

### What's good
### CLAUDE.md compliance
### Performance
<each new or changed handler, timer, hook or message and its cost with the
window closed; "no background work added" if none>
### Checks run
<what was run and its result; "Not tested in game.">

### Overall: <grade>: ship / iterate / block
```

Severity: Critical, High, Medium, Low, Nit. Before giving one, verify the
finding in the code: an intentional design decision or a known trade-off is
not a bug, and more findings in a large PR do not by themselves mean worse
code.

## Review loop

Each round:

1. Launch a **fresh** `general-purpose` agent (no context from this
   conversation, so it is not biased by having written the code) with this
   prompt:

   ```
   You are reviewing PR #<N> on kss-t1/innominate, a World of Warcraft:
   Forever addon in Lua 5.1. Follow .claude/skills/review/SKILL.md, section
   "One-shot review", exactly: read CLAUDE.md, review the diff from
   `gh pr diff <N>`, run the checks, grade, and post the review as a PR
   comment with `gh pr comment <N> --body-file <file>`. Be critical but
   fair, and verify every finding against the code before grading it.
   ```

2. Read the posted comment and its grades:
   ```bash
   gh api repos/kss-t1/innominate/issues/<N>/comments --jq '.[-1].body'
   ```
3. All three A- or better: stop. Otherwise fix the findings on the PR
   branch, re-run the checks, commit with a message that says which review
   finding it fixes, push, and start the next round.
4. A finding that is a decision for the user (a protocol change, a
   behaviour change, a trade-off they accepted) is not fixed silently: ask.
   A finding that is wrong is answered in a PR comment, not fixed.

At most **5 rounds**; if the grades have not converged, stop and say what
blocks them.

If the fresh reviewer cannot run, say so, and label any review you write
yourself a SELF-review in its first line: it is not the independent pass the
loop exists for.

## Report

How many rounds, the final grades, the link to each review comment, what was
fixed, and what is still open. Nothing can be tested in game: say so.
