---
type: Decision
title: "Why the helper is root-owned"
description:
  "The script's root work is in one self-contained, root-owned helper that
  sources nothing, so a changed helper can't run until a person installs it,
  though an edited script can still misuse an approval."
tags:
  - install-helper
  - pam
  - privilege-escalation
  - root
  - security
  - sudo
  - tampering
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T13:20:21Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-25T07:58:37Z" }
  - { by: "human:jjloneman", at: "2026-12-31T06:05:58Z" }
  - { by: "human:jjloneman", at: "2027-01-02T15:29:41Z" }
---

# Why the helper is root-owned

An install you start from an unedited script should only run a helper a person
has already reviewed. It can't protect an approval given to an edited script:
see [What the first approval authorizes](first-approval-scope.md).

## Decision

This is the plan for the code arriving in issues 2 and 3.

- **Two parts:**
  - `bin/pam-duo-macos-updater` and `lib/*.zsh` run as the normal user, and the
    user can edit them.
  - `libexec/pam-duo-macos-updater-root` is the only file from this repo that
    the script asks `sudo` to run. It's installed as a root-owned copy.
- **The helper is one self-contained file:** it sources nothing, and lint
  enforces that.
- **Changing it needs a person:** `install-helper` shows a text diff, then
  installs it with one approval.
- **If the copies differ, it stops:** an install refuses to run and the daily
  check alerts, because a difference is either a change waiting for review or
  tampering.
- **It refuses rather than guesses.** Before swapping in a module, it stops if:
  - `failmode` isn't `secure`;
  - the Duo config isn't `root:wheel` with mode 600;
  - Duo isn't turned on;
  - the module changed since it was verified, using a root-only copy checked
    against the checksum.
- **No environment overrides:** tests replace `lib/paths.zsh` in a sandbox copy,
  and a real run reads no paths or security settings from the environment.
- **New path and marker names:** the helper gets its own path under this
  project's name, so an earlier installed helper stays untouched until cutover.

## Why

- **Otherwise any edit to the repo's root code runs as root unseen.** If root
  ran the repo's copy, a pull, an editor or a coding agent could change it, and
  the next routine approval would run the change. With a root-owned copy, the
  script stops and a person sees the diff first.
- **It doesn't stop a hostile edit to the script.** Anything running as the user
  can edit `bin/pam-duo-macos-updater`, or call `sudo` itself, and an approval
  would run what it asks for.
- **A shell script can be read.** The diff before `install-helper` is how a
  person reviews what the helper will do as root. A compiled helper would reduce
  that to comparing checksums of a file built as the user. See
  [Why zsh](why-zsh.md).
- **Small enough to review:** the helper was 232 lines, 109 of them code, as of
  2026-11-06.
  - Converted to the code conventions in issue 17, it was 436 lines on
    2026-11-11, most of the growth being comments and the blank lines the
    spacing rules need (Tested, with `wc -l`). It stays one file, so lint allows
    it 450 lines rather than the usual 300, since splitting it would mean
    several root-owned files and diffs to approve (Inference).
- **It has passed a real test:** an approved install and a denied install that
  rolled back passed with real root and real Duo on 2026-11-06, using the
  earlier copy of the helper this project starts from.

## Consequences

- **The module is still built as the normal user.** The helper installs
  whichever module the script hands it, so a process running as the user could
  feed in a malicious build. An approval would install it, and `sudo` would then
  run it as root. Only approve installs you started. Building as a separate
  unprivileged user would close this, and is out of scope for now.
- **The other modules stay user-writable.** That matches the earlier script.
  They still choose what gets built and what's reported, and what `sudo` is
  asked to run. The helper never sources them.
- **Any helper change costs a review, an approval and the real tests again,** so
  refactor it only with care.
- **Exit codes are a contract** between the helper and the main script: 0
  proven, 2 refused, 3 restored, 4 restored after a signal, 5 restore failed.
  Their names change in issue 3, and the numbers don't.

## Not verified

- This repo's copy of the helper hasn't been run as root as of 2026-12-30.
  `test/root-helper-*.test.zsh` run it as a normal user in a sandbox, including
  its refusals for a held lock, a missing module, an unsafe OpenSSL folder and a
  failed swap.
