---
type: Decision
title: "What comes from jj-kit and okf-tools"
description:
  "The zsh linter, formatter config, setup action, release steps and PR checks
  come from jj-kit, and record checks and sign-off from okf-tools, both the
  owner's, while the git hooks stay local."
tags:
  - changesets
  - ci
  - dependencies
  - github-actions
  - jj-kit
  - moratorium
  - okf-tools
  - renovate
  - scorecard
  - sign-off
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-27T20:56:57Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-26T09:33:59Z" }
  - { by: "human:jjloneman", at: "2026-12-27T23:31:45Z" }
---

# What comes from jj-kit and okf-tools

[jj-kit](https://github.com/jjloneman/jj-kit) is the owner's public repo of
shared configs and GitHub Actions. This repo had its own hand-written copies of
several, which had to be kept current one repo at a time.
[okf-tools](https://github.com/jjloneman/okf-tools), also the owner's, checks
records like this one and signs them off. None of this tooling runs in the tool
itself.

## Decision

The owner asked on 2026-12-25 for as many of the recommended pieces as fit, and
approved the plans in [#69] and [#23] that day.

### jj-kit

- **Taken as packages:** the formatter config for zsh, the changelog format, the
  README's badge row, the size check on `AGENTS.md`, and, since [#68], the zsh
  linter, as [Where the zsh linter lives](shared-zsh-lint.md) says.
- **Taken as actions and workflows:** the setup steps, the changeset check, the
  two release steps, the owner's approval of a version PR, and the OpenSSF
  Scorecard run.
- **The owner's own packages skip the 7-day wait.** `@jjloneman/*` is exempt in
  `pnpm-workspace.yaml`, and in Renovate so are both repos' packages and
  jj-kit's actions. What they pull in still waits, except in okf-tools' sign-off
  and dashboard workflows, as [below](#consequences).
- **The release runs as two jobs.** One decides what to do with read access. The
  other opens the version PR or tags, with write access, and installs only
  `dependencies`.
- **Every action is pinned by commit SHA,** with its version in a comment, and
  the one Docker image by its digest.
- **`main`'s branch rules are kept as code,** in `.github/rulesets/main.json`.
  The owner approves applying each change to GitHub.

Options that lost:

- **Rejected: jj-kit's git hooks.** Its pre-commit formats staged files, and
  lints them with ESLint, which isn't used here. The hooks here refuse a partly
  staged file, lint an export of exactly what will be committed, and lint every
  commit a push adds.
- **Rejected: jj-kit's ESLint and TypeScript packages.** The only TypeScript
  here is the short formatter config.
- **Rejected: keep the local setup action.** jj-kit's does the same three steps,
  and can also turn its cache off for the release jobs.
- **Rejected: leave Markdown unwrapped.** It would avoid one large reformat, but
  keep a setting that differs from the owner's other repos.
- **Rejected: wait for the shared zsh linter in [#68].** It wasn't published on
  2026-12-26, and it needs the exemption this adds, so the owner had this go
  first, and the linter came in its own change.

### okf-tools

- **Records are checked** by `okf check --strict` in `pnpm check` and on every
  pull request, with its `recommended-tags` rules, `issue-links` and `wikilink`.
- **Only the owner may sign off.** They can use `pnpm okf:verify` in a terminal,
  a pull request's sign-off comment, a box on the dashboard issue, or a manual
  run of the sign-off workflow.
  - **On GitHub,** `signers` in `okf.config.json` enforces it, with the owner's
    login alone.
  - **In a terminal,** only the rule in `AGENTS.md` does. `okf verify` writes
    the owner's name for whoever runs it (Tested 2026-12-26, in a scratch copy).
- **The GitHub ways use an existing app of the owner's.** Its key is in the
  `okf-sign-off` environment, which only `main` can use.
- **The workflows and the package move together.** `okf init` pins the workflows
  to the installed release, so Renovate leaves them alone and bumps the package
  on a branch of its own.
- **Lint's two record rules stay.** `okf check` passes a record with no
  `generated`, and a signed-off one with no `status`, and lint reports both
  (Tested 2026-12-26). Lint is also all the git hooks run.

Options that lost:

- **Rejected: only the sign-off command,** which would leave mistakes in records
  to the two lint rules.
- **Rejected: sign-off from the dashboard alone.** A pull request's drafts would
  merge unsigned, and each would need a second pull request.
- **Rejected: a new app for this repo,** one more private key to keep, for the
  same permissions.
- **Rejected: the app's key as a repository secret,** which a workflow on any
  branch could read.
- **Rejected: `source-uncited`,** which wants a footnote for every listed
  source. Adding them would change signed-off records.
- **Rejected: `tags-vocabulary`,** a fixed list of tags, which this few records
  don't need.
- **Rejected: `okf check` in the pre-commit hook.** The hook lints an export of
  the index, which has no `node_modules` to run it from. Since [#68] the hook
  runs the zsh linter from the checkout's own, so this could be reopened, but
  every pull request already runs the check.

## Why

- **The 7-day wait guards against someone else's bad release.** The owner
  controls `@jjloneman/*`, so the wait only delayed fixes. An attacker who took
  over the owner's npm account would get past it (Inferred 2026-12-26).
- **The job that can push should run the least code.** The old release job
  installed every dev tool beside a write token. The new one installs 41
  packages, the Changesets CLI and what it needs (Tested 2026-12-26, in a
  scratch copy).
- **A tag can be moved to other code, and a commit SHA can't,** so a pin by SHA
  runs only what was reviewed.
- **Rules nobody checks get missed.** "Every PR carries a changeset" was only a
  line in `AGENTS.md`.
- **Signing off by hand is easy to get subtly wrong,** such as a `verified` time
  earlier than the edit it covers.
- **The formatter swap changed no zsh.** jj-kit's config uses the same
  `prettier-plugin-sh` and `sh-syntax` versions, and reformatting changed only
  Markdown (Tested 2026-12-26). That matters because
  [the formatter has corrupted zsh before](../references/zsh-scripting-rules.md#formatter-bug).

## Consequences

- **A bad jj-kit release can break this repo's CI or release** the day it ships.
  Renovate opens it as its own PR, so it's still reviewed before it merges.
- **The version PR needs two approvals from the owner:** its waiting workflow
  runs, then a review of its latest commit. The review is only advice until it's
  a required check.
- **A package Changesets loads must be in `dependencies`.** The
  `🚀 Release install` job fails on the PR when one isn't.
- **The Scorecard result is public,** and a low first score is normal for a repo
  with one maintainer.
- **An okf-tools bump fails CI** until `pnpm exec okf init` is run on its
  branch.
- **An agent using the owner's login could sign off as them,** since GitHub
  can't tell the two apart. `AGENTS.md` forbids it, and nothing enforces that.
- **The app's key is used on every push to `main`,** to rebuild the dashboard's
  pull request, and by each way of signing off on GitHub: a box, a comment or a
  manual run. Anyone can post the comment, `/okf verify` or `/okf leave-draft`,
  and okf-tools then refuses anyone who isn't in `signers`. The jobs that hold
  the key never check out this repo's code.
- **Those jobs, and the one that writes the dashboard issue, skip the 7-day wait
  for indirect packages.** They install okf-tools with no lockfile, so npm takes
  the newest version its dependencies allow. In the jobs that hold the key,
  install scripts are off, and npm checks each package's signature first.
  [okf-tools#572] asks for a wait there too.
- **A pull request with a draft record shows a red `⏳ OKF drafts` status.** It
  isn't a required check, so it blocks nothing.

## Not verified

- **The release jobs and the owner's approval check** can run for real only
  after they're on `main`.
- **Renovate's updates of the action pins.** A local dry run read every pin and
  put jj-kit's packages in one group, but without a GitHub token it couldn't
  look up new versions of the actions (Tested 2026-12-26).
- **A release that stops partway,** with the tag pushed but no GitHub release.
  Creating it by hand with `gh release create` is the fallback.
- **Signing off from GitHub.** Both workflows run from `main`, so neither could
  run before this merged.

[#23]: https://github.com/jjloneman/pam-duo-macos-updater/issues/23
[#68]: https://github.com/jjloneman/pam-duo-macos-updater/issues/68
[#69]: https://github.com/jjloneman/pam-duo-macos-updater/issues/69
[okf-tools#572]: https://github.com/jjloneman/okf-tools/issues/572
