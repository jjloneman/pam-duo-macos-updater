---
okf_version: "0.3"
title: "Decisions"
description:
  "Why the tool works as it does, from its approvals and root helper to its
  downloads, alerts and repo tooling."
---

# Decisions

- [Fixes found in review](review-fixes.md) - What code reviews and the owner's
  review found wrong in this repo's lint, test and coverage tooling and its
  helper, what prevents each now, and how that's verified, so similar work can
  fail faster.
- [How a dead daily check gets noticed](dead-daily-check.md) - Each good daily
  check will put off a warning held by ntfy, so the phone hears only when checks
  stop, and install will run a check at once.
- [How tests load a module](test-seam.md) - A test sources a module from lib
  directly and defines stand-ins for whatever it calls, and one file holds every
  setting the modules use, for tests to replace.
- [What auto and status return for standing problems](standing-problems.md) -
  Both commands print every problem that needs a person and return 1, using one
  list, while a release that is ready or held never counts.
- [What comes from jj-kit and okf-tools](repo-tooling.md) - The zsh linter,
  formatter config, setup action, release steps and PR checks come from jj-kit,
  and record checks and sign-off from okf-tools, both the owner's, while the git
  hooks stay local.
- [What confirms OpenSSL's download](openssl-checksum.md) - An OpenSSL download
  will be built only when GitHub has locked its release or Homebrew's checksum
  matches, unless a person types a checksum for that build.
- [What the 7-day wait covers](release-moratorium.md) - A release will have to
  be 7 days old, and so will its tarball by its own server's date, so a file
  swapped on an old release waits too.
- [What the first approval authorizes](first-approval-scope.md) - An approval
  unlocks sudo for any command in that terminal, so the docs promise only what
  the root-owned helper guarantees, and narrowing the approval is left to
  issue 30.
- [Where the zsh linter lives](shared-zsh-lint.md) - The zsh linter that began
  here is now the owner's jj-kit-zsh-lint package. This repo keeps a config,
  three rules of its own and git hooks that run the installed package.
- [Who can read the tool's files and topic](private-files.md) - New state and
  log folders will be private, a topic file others can open will bring a
  warning, and curl will read the topic itself, so it stays out of ps.
- [Why Duo](why-duo.md) - It uses Duo because its phone push approves sudo from
  anywhere for free, while other authenticators need a typed code, a work
  account, or someone at the Mac.
- [Why failmode must come before other settings](failmode-position.md) - Duo
  stops at the first config line it can't read, so the helper accepts only ikey,
  skey and host above failmode = secure.
- [Why it builds from source](build-from-source.md) - The module and its OpenSSL
  are compiled from source with root-owned paths built in, because Homebrew's
  copies depend on files the user can write.
- [Why the daily check waits for an update](check-during-build.md) - The daily
  check waits up to an hour for a running update to end, so it never alerts
  about a state that's about to change.
- [Why the helper is root-owned](root-owned-helper.md) - The script's root work
  is in one self-contained, root-owned helper that sources nothing, so a changed
  helper can't run until a person installs it, though an edited script can still
  misuse an approval.
- [Why the install takes two approvals](two-approvals.md) - One approval starts
  the root helper and a second proves the new module approves sudo, with the old
  module restored if the proof doesn't pass.
- [Why the proof needs autopush](autopush.md) - The install's second approval
  can't be answered by typing, so Duo's autopush must be on, and the helper will
  refuse a config without it.
- [Why zsh](why-zsh.md) - It stays in zsh because root needs a root-owned shell
  that ships with macOS, a text helper can be reviewed, and runtime speed
  doesn't matter here.
