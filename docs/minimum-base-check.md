# Minimum base check

**Ticket:** [MOB-6305](https://eurostar.atlassian.net/browse/MOB-6305)

## Why does this exist?

When a fundamental change lands on `main` (a dependency upgrade, codegen change, build config change, …),
open PRs that were written against the old world can still pass CI — their code was correct when it was
pushed, and there are no textual merge conflicts. Merging them then breaks `main`.

We don't want to force every PR to always be up to date with `main` (that would slow everyone down),
so instead we **selectively** require a rebase only after a fundamental change merges.

## I'm blocked by the `minimum-base` check — what do I do?

Your branch is missing a fundamental change that has already been merged. Fix it with any one of:

- Press **Update branch** on your PR, or
- `git fetch origin && git rebase origin/main` and force-push, or
- `git fetch origin && git merge origin/main` and push.

Pushing re-runs the check and it will go green. You may also want to re-run your other CI against the
updated branch — that's the point: your code now actually builds against the new `main`.

## How do I mark a PR as a fundamental change? (platform team)

Add the **`requires-rebase`** label to the PR **before merging it**. That's all. When it merges:

1. The _Minimum base broadcast_ workflow posts a failing `minimum-base` status to every open PR
   targeting `main`, blocking their merge immediately — including PRs that were already green.
2. From then on, the _Minimum base_ check requires every PR branch to contain your PR's squash commit
   as an ancestor before it can merge.

Use the label sparingly: every open PR will have to update before it can merge.

## How it works

- `scripts/check-minimum-base.sh` lists merged PRs labelled `requires-rebase` and verifies the PR head
  contains each of their merge commits (`git merge-base --is-ancestor`).
- `.github/workflows/minimum-base-check.yml` runs that script on every PR event and posts a
  `minimum-base` commit status (success/failure) on the PR head. It uses `pull_request_target` so it can
  write statuses for fork PRs; it deliberately never checks out or executes PR code.
- `.github/workflows/minimum-base-broadcast.yml` runs on pushes to `main` and handles the
  "already-green PR" problem by pushing failing statuses to all open PRs the moment a marked PR merges.
- Making `minimum-base` a **required status check** in the branch ruleset is what actually blocks merging.

## Activation checklist (not yet active)

1. Merge this prototype to `main` (workflows only trigger from the default branch for
   `push`/`pull_request_target`).
2. Create the `requires-rebase` label in the repo.
3. Add `minimum-base` to the required status checks in the `default` branch ruleset.
4. Dry run: label a trivial merged-safe PR, merge it, and confirm open PRs go red and recover after
   **Update branch**.

## Known limitations (prototype)

- Assumes squash merges (true for this repo): each push to `main` maps to one PR. Merge commits or
  multi-commit pushes would only be resolved via the head commit.
- Considers the 50 most recently merged `requires-rebase` PRs (configurable via `MARKED_PR_LIMIT`).
- The broadcast flags **all** open PRs, including drafts; they recover as soon as they update.
- Statuses are posted by the `github-actions` app; the required check must be configured to accept that
  source.
