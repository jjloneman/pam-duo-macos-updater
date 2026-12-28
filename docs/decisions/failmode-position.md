---
type: Decision
title: "Why failmode must come before other settings"
description:
  "Duo stops at the first config line it can't read, so the helper accepts only
  ikey, skey and host above failmode = secure."
tags:
  - config
  - duo
  - fail-open
  - failmode
  - ini
  - parser
  - typo
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-28T16:19:40Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-26T09:33:59Z" }
  - { by: "human:jjloneman", at: "2026-12-28T17:52:37Z" }
sources:
  - id: duo-unix-docs
    resource: https://duo.com/docs/duounix
    title: Duo Unix - two-factor authentication with PAM
  - id: duo-unix-source
    resource: https://github.com/duosecurity/duo_unix/tree/duo_unix-2.5.0
    title: duo_unix 2.5.0 source
  - id: duo-unix-source-2-3-0
    resource: https://github.com/duosecurity/duo_unix/tree/duo_unix-2.3.0
    title: duo_unix 2.3.0 source
  - id: helper-config-test
    resource: ../../test/helper-config.test.zsh
    title: The configs the helper must accept and refuse
---

# Why failmode must come before other settings

Duo's config must hold `failmode = secure`, or `sudo` can succeed with no push
and no password. Having the line isn't enough. Duo reads the file from the top
and stops at the first line it can't read, so a typo above that line has the
same effect as leaving it out.

## Decision

The owner chose this on 2026-12-25.

- **Only `ikey`, `skey` and `host` may be set above `failmode = secure`,** each
  written as the name, optional spaces, then `=`. Every other setting goes below
  it.
- **Blank lines, comments and `[section]` headers may sit there too.** A header
  must be alone on its line, with only letters, digits and underscores between
  the brackets. Duo reads ` ;` as the start of a comment, so it stops at
  `[duo ;x]` and at `ikey ;= x` (Tested 2026-12-25).
- **No line may be indented,** comments included. Duo reads an indented line as
  more of the setting above it.
- **No line may be 199 bytes or longer.** Duo can cut one there and read the
  rest as a new line.
- **`failmode` is set exactly once.**
- **The check compares bytes,** with `LC_ALL=C`, as Duo does.
- **A check that can't run refuses,** such as when `grep` can't read the file.
- **The refusal says what to move,** and never prints a line of the file, which
  may hold the secret key.

The helper refuses a file that breaks any of these before it swaps anything,
since [issue 25](https://github.com/jjloneman/pam-duo-macos-updater/issues/25).
Before that, it only looked for the `failmode = secure` line, wherever it was.

Options that lost:

- **Rejected: nothing above the line.** It's the simplest rule, but it refuses
  the layout of Duo's own sample file, so nearly everyone would have to edit a
  file that is safe.
- **Rejected: also allow `pushinfo` and `autopush`.** That would accept the
  example in Duo's docs with `failmode` added at the end. Duo works without
  those two, so it could drop one. A config with it above the line would then
  fail open, and the helper would still accept it.
- **Rejected: allow every setting Duo knows.** The list changes between Duo
  versions, and a wrong value for some settings also stops Duo, so the helper
  would have to check values too.
- **Rejected: only document it.** A typo could still leave `sudo` open with no
  sign of it.
- **Rejected: allow indented comments.** None made Duo fail open (Tested
  2026-12-25). But 2.3.0 reads an indented `#` comment as a value, which can
  replace the host or turn `autopush` off (Sourced 2026-12-25)
  [duo-unix-source-2-3-0].
- **Rejected: drop the long-line rule,** since 2.5.0 reads long lines whole
  (Sourced 2026-12-25) [duo-unix-source]. The module kept for a restore may be
  older, and 2.5.0 still cuts a line that holds a NUL byte (Tested 2026-12-25).

## Why

How Duo reads the file (Sourced 2026-12-25):

- **It stops at the first line it can't read,** then acts on the `failmode` it
  has so far, which starts as `safe` [duo-unix-source]. With `safe`, `pam_duo`
  reports success. 2.3.0 does the same [duo-unix-source-2-3-0]. Duo's docs also
  say it lets users in when the config holds invalid information
  [duo-unix-docs].
- **An unknown setting, a line with no `=` and an unfinished `[section` all stop
  it** [duo-unix-source]. So do some wrong values, such as `min_tls = 9`.
- **`ikey`, `skey` and `host` can't stop it with a bad value.** Duo stores
  whatever they hold [duo-unix-source]. They're also the only settings its docs
  mark as required [duo-unix-docs], so Duo is unlikely to stop knowing them.
- **The settings it knows do change.** `disable_ca_pinning` is in 2.5.0 and not
  in 2.3.0.

How the rules compare (Tested 2026-12-25): Duo's own config code from each
version was compiled with a small driver, and read 29 written configs and 1,500
random ones. Each rule ran on the same files as `grep` patterns with `LC_ALL=C`.
These are the files each rule accepted although Duo would fail open:

| Rule                               | Duo 2.3.0 | Duo 2.5.0 |
| :--------------------------------- | --------: | --------: |
| Any `failmode = secure` line, once |       134 |       112 |
| Nothing above the line             |         0 |         0 |
| `ikey`, `skey` and `host` above it |         0 |         0 |
| Also `pushinfo` and `autopush`     |         0 |         0 |
| The chosen rule, any line length   |        18 |         1 |

With a UTF-8 locale instead, the chosen rule accepted 4 of the written configs
that fail open, because `grep` then takes a Unicode space for a plain one and
counts characters rather than bytes.

### The helper's own code

The helper's function itself was compared with Duo's parser (Tested 2026-12-28).

- **How:** Duo's `lib/ini.c` and `lib/util.c` from each version were compiled
  with a small driver that reads a config and prints the `failmode` it ends
  with, in the C locale and a UTF-8 one. The helper ran from a UTF-8 locale. A
  config counts as failing open if any of those four runs ended with `safe`.
- **Result:** of 3,222 configs, 222 written and 3,000 random, Duo failed open on
  1,745. The helper accepted none of those. The helper before issue 25 accepted
  466 of them.
- **What the repo's tests keep:** 39 written configs, each grouped by the
  verdict Duo's parser gave it.[^helper-config-test] They don't run Duo's
  parser, so a new Duo version means comparing again. The driver and the random
  configs aren't in this repo, so they'd have to be written again first.

## Consequences

- **An installed helper has this check only once it's updated,** by running
  `install-helper`.
- **An install may be refused until the line is moved.** A config that sets
  anything but those three above `failmode` has to have the line moved up, by
  its owner, as root.
- **A refused config also holds up a restore.** If an earlier install never
  finished, its unproven module stays live until the config passes (Tested
  2026-12-28).
  [Issue 27](https://github.com/jjloneman/pam-duo-macos-updater/issues/27) is to
  restore first.
- **A typo below the line is still accepted.** Duo then fails closed (Tested
  2026-12-25), and `sudo` asks for the password (Inferred 2026-12-25 from the
  PAM line being `sufficient`).
- **`failmode = secure ; note` is refused,** as it always was, though Duo
  accepts it (both Tested 2026-12-25).

## Not verified

- **A real install with this check,** as root, with a real config.
- **The tested Mac's config wasn't read,** so whether it needs the line moved
  isn't known.
- **Whether `sudo` passes the caller's locale or `GREP_OPTIONS` to the helper.**
  Setting `LC_ALL` and clearing `GREP_OPTIONS` make it not matter.
- **Other ways past the push aren't covered.** A `groups` setting can leave a
  user out of Duo, as [Why the proof needs autopush](autopush.md) says. The
  `conf=` option on the PAM line can point Duo at another file, which the helper
  never reads (Sourced 2026-12-25) [duo-unix-source].

[^helper-config-test]: The configs the helper must accept and refuse.
