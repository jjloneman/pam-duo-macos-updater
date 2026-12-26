---
type: Decision
title: "What the first approval authorizes"
description:
  "An approval unlocks sudo for any command in that terminal, so the docs
  promise only what the root-owned helper guarantees, and narrowing the approval
  is left to issue 30."
tags:
  - duo
  - pushinfo
  - root
  - security
  - sudo
  - ticket
  - timestamp
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T06:29:37Z" }
verified: { by: "human:jjloneman", at: "2026-12-25T07:58:37Z" }
sources:
  - id: apple-sudo-check
    resource: https://github.com/apple-oss-distributions/sudo/blob/sudo-114.100.11/sudo/plugins/sudoers/check.c
    title: Apple's sudo source, check.c
  - id: duo-pam-manual
    resource: https://github.com/duosecurity/duo_unix/blob/master/pam_duo/pam_duo.8
    title: pam_duo manual
  - id: duo-pam-source
    resource: https://github.com/duosecurity/duo_unix/blob/master/pam_duo/pam_duo.c
    title: Duo Unix source, pam_duo.c
  - id: sudo-manual
    resource: https://www.sudo.ws/docs/man/sudo.man/
    title: sudo manual
  - id: sudoers-manual
    resource: https://www.sudo.ws/docs/man/sudoers.man/
    title: sudoers manual
---

# What the first approval authorizes

An install starts with `sudo -v`, which asks for an approval without naming a
command. Until 2026-12-25 the script's header and `SECURITY.md` said an edited
script couldn't misuse that approval. It can.

## Decision

- **Promise only what the helper guarantees.** The script stops if the installed
  helper differs from the repo's copy, so a changed helper doesn't run until a
  person installs it. Nothing promises that an approval is safe with an edited
  script.
- **Leave the install code alone for now.** Narrowing the approval goes to
  [#30], after [#19] moves that code.
  - The way to do it is `sudo -k <helper>`, which asks afresh and caches
    nothing, so the approval would start the helper and unlock nothing else.
  - It needs the wait for the swap reworked, since that would begin before the
    approval, and a real install to prove it.
- **Rejected: starting the helper with a plain `sudo <helper>`, and having it
  put itself in the background.** The helper would need a rewrite, a review, a
  reinstall and real tests, and the approval would still be cached for other
  commands.
- **Rejected: `sudo -K`, which ends approvals in every terminal.** The user's
  other terminals would each need a new push, and an approval only works in its
  own terminal anyway.
- **Rejected: a sudoers setting,** such as `timestamp_timeout=0`,
  `timestamp_type=ppid` or a rule allowing only the helper. Each is a root
  change that affects all of the user's `sudo` use. With no caching, today's
  `sudo -n` start would fail (Inference).
- **Rejected: a root-owned copy of the whole script.** A process running as the
  user would skip it and call `sudo` itself.

## Why

- **No way of calling `sudo` closes this.** Anything running as the user can run
  `sudo` with any command and send a push, with or without this script.
  Narrowing the approval only limits what an honest run leaves behind.
- **An edited script needn't ask for a different command.** The helper installs
  whichever module the script hands it, and `sudo` then runs that module as
  root.
- **The push can't settle it.** On macOS, a command shown in a push comes from
  whoever ran `sudo`, so it can be blank or false.

## Evidence

- **An approval isn't tied to a command** (Sourced 2026-12-25):
  - `sudo -v` updates the cached credentials and runs nothing [sudo-manual].
  - Any later `sudo` in the same terminal can use them, for 5 minutes by default
    [sudoers-manual].
- **`sudo -k <command>` ignores cached credentials and doesn't update them**
  (Sourced 2026-12-25) [sudo-manual] [apple-sudo-check]. It also leaves an
  earlier approval in place, so a plain `sudo -k` still has to come first.
- **Duo can send the command with a push,** if `pushinfo` is on, which it isn't
  by default [duo-pam-manual]. The module reads it from the `SUDO_COMMAND`
  environment variable [duo-pam-source] (Sourced 2026-12-25).
- **On macOS the module sees the caller's `SUDO_COMMAND`, not sudo's** (Tested
  2026-12-25, with stand-ins):
  - `sudo` answers `getenv` from a private copy, but a macOS module calls the
    system library's `getenv` instead. `nm -m` shows the installed `pam_duo.so`
    does.
  - A stand-in host with its own `getenv` loaded a stand-in module. The module
    saw nothing by default, and a false command when the caller set one.

## Consequences

- **Only approve installs you started, from a copy you trust,** and deny a push
  you didn't expect at that moment.
- **`sudo` stays unlocked in that terminal after an install,** because the
  second approval is cached too. The script doesn't clear it, so it lasts until
  it times out, 5 minutes by default. [#30] covers clearing it.

## Not verified

- No real `sudo` or Duo push was used, so what a real push shows on macOS is
  inferred from the stand-ins and the source.
- `sudo -k <helper>` hasn't been run by this tool. A password prompt would come
  from a background job, and whether Ctrl-C cancels it is unchecked.

## Links

- [#45], where this was decided.
- [Why the helper is root-owned](root-owned-helper.md)
- [Why the install takes two approvals](two-approvals.md)

[#19]: https://github.com/jjloneman/pam-duo-macos-updater/issues/19
[#30]: https://github.com/jjloneman/pam-duo-macos-updater/issues/30
[#45]: https://github.com/jjloneman/pam-duo-macos-updater/issues/45
