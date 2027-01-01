---
type: Decision
title: "Why the proof needs autopush"
description:
  "The install's second approval can't be answered by typing, so Duo's autopush
  must be on, and the helper will refuse a config without it."
tags:
  - autopush
  - duo
  - passcode
  - proof
  - sudo
  - verified-push
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-01T06:07:50Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-25T07:58:37Z" }
  - { by: "human:jjloneman", at: "2027-01-01T09:04:12Z" }
sources:
  - id: duo-unix-docs
    resource: https://duo.com/docs/duounix
    title: Duo Unix - two-factor authentication with PAM
  - id: duo-unix-source
    resource: https://github.com/duosecurity/duo_unix/tree/duo_unix-2.5.0
    title: duo_unix 2.5.0 source
  - id: sudo-source
    resource: https://github.com/sudo-project/sudo/tree/v1.9.17p2
    title: sudo 1.9.17p2 source
---

# Why the proof needs autopush

An install's second approval runs `sudo` in a way that nothing can be typed
into, so [a password can't stand in for Duo](two-approvals.md). That also means
nobody can answer if Duo asks which method to use. `autopush` makes Duo pick the
method itself.

## Decision

The owner chose this on 2026-12-25.

- **`autopush = yes` is a requirement,** and the docs say so.
- **The helper will refuse a config without it,** before it swaps anything, and
  say why.
  [Issue 73](https://github.com/jjloneman/pam-duo-macos-updater/issues/73) adds
  that check. Until then, only the docs say it.
- **The check must read the file as Duo does.** A stricter one would refuse a
  setup that works.

Options that lost:

- **Rejected: only document it.** Someone who misses the line gets a failed
  install after 3 minutes, with no hint of the cause.
- **Rejected: leave it alone.** The requirement would only show in Duo's source.
- **Rejected: answer Duo's question automatically,** with an askpass program
  that replies "1". Method 1 may not be a push. `sudo` also asks the same
  program for the password, so it would have to tell the two questions apart by
  wording that Duo can change.
- **Rejected as a replacement: restore as soon as the second approval fails.**
  It would help after any failure, but it still swaps the module for nothing and
  doesn't say what to fix. It could be added later.

## Why

Without `autopush`, no push can arrive (Sourced 2026-12-25, not run):

- **Duo asks a question instead.** `autopush` is off by default, and then the
  user is prompted to choose a method [duo-unix-docs]. If the answer can't be
  read, `pam_duo` gives up without sending a push [duo-unix-source].
- **`sudo -A` sends that question to the askpass program,** the same as a
  password prompt [sudo-source]. The proof's askpass program is
  `/usr/bin/false`, which never answers.
- **The install then rolls back.** The module is already swapped by then, so the
  helper waits out its 3 minutes and restores the old one. The script says only
  that no Duo approval arrived.

How Duo reads the setting (Sourced 2026-12-25, not run) [duo-unix-source]:

- It's on for exactly `yes`, `true`, `on` or `1`, in lowercase. Anything else is
  off, with no error.
- The last `autopush` line wins.

Duo's source was read at duo_unix 2.5.0, the version installed on the tested Mac
as of 2026-12-25, and at 2.3.0. Both behave the same here.

## Consequences

These come from Duo's docs and source (Sourced 2026-12-25, not run):

- **It applies to every `sudo`, not only installs.** Each one contacts your
  phone without asking first, and passcodes can't be typed at Duo's prompt
  [duo-unix-docs].
- **It may call instead of push.** Duo falls back to a phone call when a push
  isn't available [duo-unix-docs].
- **`verified_push` can't be used with it** [duo-unix-docs]. With both on and
  `failmode = secure`, `pam_duo` refuses every login [duo-unix-source], so a
  setup that needs `verified_push` can't use this tool.
- **`prompts = 1` is worth setting too,** as Duo recommends with `autopush`
  [duo-unix-docs]. `pam_duo` tries again after a denied push, up to `prompts`
  times, and the default is 3.
- **The helper's check will refuse some installs that pass today:** those
  without `autopush` where Duo lets the user through with no push, as below.
  Nobody approved those.

## Not verified

- **No install has been run with `autopush` off.** The failure is read from
  source.
- **The tested Mac's config wasn't read.** Its installs on 2026-11-06 got
  pushes, so `autopush` must be on there, and its denied push wasn't repeated,
  so `prompts` is probably 1 (Inferred 2026-12-25).
- **The proof can pass with no push, whatever `autopush` says.** `pam_duo`
  succeeds without one when Duo's server answers "allow" outright, as for an
  account on bypass, or when the config's `groups` setting leaves the user out
  (Sourced 2026-12-25) [duo-unix-source]. Another PAM module could pass it too,
  which [Why the install takes two approvals](two-approvals.md#touch-id) covers.
- **Whether macOS's own build of `sudo` differs from the 1.9.17p2 source**
  wasn't checked.
- **What happens when Duo's own policy requires a verified push** wasn't
  checked.
