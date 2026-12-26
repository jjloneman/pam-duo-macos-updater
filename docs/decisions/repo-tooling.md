---
type: Decision
title: What comes from jj-kit
description:
  The formatter config, setup action, release steps and PR checks come from
  jj-kit, the owner's shared repo tooling, while the zsh lint and git hooks stay
  local.
tags:
  [
    changesets,
    ci,
    dependencies,
    github-actions,
    jj-kit,
    moratorium,
    release,
    renovate,
    scorecard,
  ]
status: draft
generated: { by: claude-code/claude-opus-5-6, at: 2026-12-26T08:34:50Z }
---

# What comes from jj-kit

[jj-kit](https://github.com/jjloneman/jj-kit) is the owner's public repo of
shared configs and GitHub Actions. This repo had its own hand-written copies of
several, which had to be kept current one repo at a time. None of this tooling
runs in the tool itself.

## Decision

The owner asked on 2026-12-25 for as many of the recommended pieces as fit, and
approved the plan in [#69] that day.

- **Taken as packages:** the formatter config for zsh, the changelog format, the
  README's badge row, and the size check on `AGENTS.md`.
- **Taken as actions and workflows:** the setup steps, the changeset check, the
  two release steps, the owner's approval of a version PR, and the OpenSSF
  Scorecard run.
- **The owner's own packages skip the 7-day wait.** `@jjloneman/*` is exempt in
  `pnpm-workspace.yaml`, and jj-kit's packages and actions are in Renovate. What
  they pull in still waits.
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
  first.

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

## Not verified

- **The release jobs and the owner's approval check** can run for real only
  after they're on `main`.
- **Renovate's updates of the action pins.** A local dry run read every pin and
  put jj-kit's packages in one group, but without a GitHub token it couldn't
  look up new versions of the actions (Tested 2026-12-26).
- **A release that stops partway,** with the tag pushed but no GitHub release.
  Creating it by hand with `gh release create` is the fallback.

[#68]: https://github.com/jjloneman/pam-duo-macos-updater/issues/68
[#69]: https://github.com/jjloneman/pam-duo-macos-updater/issues/69
