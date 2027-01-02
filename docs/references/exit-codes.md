---
type: Reference
title: "Exit codes"
description:
  "What each exit status of the script and the root-owned helper means, and what
  has happened to the installed module at each."
tags:
  - errors
  - exit-codes
  - helper
  - pam
  - restore
  - root
  - status
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T13:20:37Z" }
verified:
  - { by: "human:jjloneman", at: "2026-11-11T22:29:32Z" }
  - { by: "human:jjloneman", at: "2026-12-27T18:23:39Z" }
  - { by: "human:jjloneman", at: "2026-12-31T06:05:58Z" }
  - { by: "human:jjloneman", at: "2027-01-01T09:04:12Z" }
  - { by: "human:jjloneman", at: "2027-01-02T11:35:24Z" }
  - { by: "human:jjloneman", at: "2027-01-02T12:35:34Z" }
  - { by: "human:jjloneman", at: "2027-01-02T15:29:41Z" }
---

# Exit codes

Read from the code imported in issue 2, on 2026-11-10 (Inference, from reading
the code, unless a row or section says Tested).

## The helper

`libexec/pam-duo-macos-updater-root` runs as root, through `sudo`, and swaps in
a verified module. Its exit status says what happened to the installed module.
**These numbers don't change**, because the script reads them. The helper names
them with `EXIT_*` constants.

| Status | Name                         | The module afterwards               | When                                                                                                           |
| -----: | :--------------------------- | :---------------------------------- | :------------------------------------------------------------------------------------------------------------- |
|    `0` | `EXIT_PROVEN`                | The new one, proven                 | A Duo approval arrived through the new module before the timeout.                                              |
|    `2` | `EXIT_REFUSED`               | Unchanged, or the old one, restored | It refused to install: bad arguments, not root, the lock held, an unsafe config, no module, or a changed file. |
|    `3` | `EXIT_RESTORED`              | The old one, restored               | No approval arrived before the timeout.                                                                        |
|    `4` | `EXIT_RESTORED_AFTER_SIGNAL` | The old one, restored               | A hangup, interrupt or terminate signal arrived after the swap began, such as a closed terminal.               |
|    `5` | `EXIT_RESTORE_FAILED`        | Unknown: **test `sudo` right away** | Restoring the old module failed, after a timeout, a signal, or an earlier install's leftover marker.           |

- **A failed swap is still `2`:** if moving the new module into place fails, the
  old module is still the live one.
- **Restoring first:** a marker left by an unfinished install makes the helper
  restore the old module before it checks the config or anything else on disk.
  So a `2` can follow a restore, and the helper's output then says
  `restored the previous module`. Only bad arguments, not being root and a lock
  it can't take come first, and those restore nothing, so an unproven module
  stays live. If the restore fails, it exits `5` without swapping (Tested
  2027-01-02).
- **Any other status** is unexpected, and the script says to test `sudo`.
- **Tested on 2026-12-30, in a sandbox and not as root:** the
  `test/root-helper-*.test.zsh` files check all five statuses, and the module
  and marker each one leaves. `test/helper-handoff.test.zsh` checks what the
  script says after `0`, `2`, `3` and `5`. A swap as root needs a real run.

## The script

`bin/pam-duo-macos-updater` runs as the user.

| Status | Meaning                                                                                                                                         |
| -----: | :---------------------------------------------------------------------------------------------------------------------------------------------- |
|    `0` | The command did what it was asked, or there was nothing to do, such as `auto` on a Mac that doesn't use Duo. `--help` and `-h` print the usage. |
|    `1` | Something failed, and the script printed why. The daily `check` also sends an alert where it can.                                               |
|    `2` | Usage: no subcommand or an unknown one, an option it doesn't take, or an option before it. Nothing ran.                                         |

- **A helper failure becomes `1`:** the script maps the helper's status to a
  message, shows the last lines of the helper's log, and exits `1`.

### Standing problems

`auto` and `status` also run while something is already wrong, and both count
the same list. This is what each returns when that is the only problem and no
update is ready. Tested on 2027-01-02, in a sandbox with stand-ins for launchd
and the network: some rows by running the whole script, in
`test/whole-script.test.zsh`, and the rest by their module's own test. The ntfy
topic's row was Tested on 2026-12-27, before the change.

| Problem                                                                     | `auto` | `status` |
| :-------------------------------------------------------------------------- | -----: | -------: |
| The daily job isn't loaded, or hasn't succeeded for 3 days                  |    `1` |      `1` |
| The last daily check failed, and none has succeeded since                   |    `1` |      `1` |
| An install never finished                                                   |    `1` |      `1` |
| The helper is missing, not safely owned by root, or differs from the repo's |    `1` |      `1` |
| An installed release is no longer listed                                    |    `1` |      `1` |
| OpenSSL's series is within 30 days of the end of its support, or past it    |    `1` |      `1` |
| OpenSSL's series is 31 to 180 days from that end                            |    `0` |      `0` |
| The module is missing, where the daily job was set up                       |    `1` |      `1` |
| The module is missing on a Mac with no sign of Duo                          |    `0` |      `0` |
| The module's versions can't be read                                         |    `1` |      `1` |
| An alert is standing, but its problem is over                               |    `0` |      `0` |
| The ntfy topic file is missing, and no alert has been due                   |    `0` |      `0` |

- **The rules are in**
  [What auto and status return for standing problems](../decisions/standing-problems.md).
- **A missing module hides only the release lookup,** which needs it. Both
  commands still report the rest. "Set up" means the job's plist exists, and an
  install that never finished counts the same.
- **A job that has never succeeded** counts once its plist is 3 days old, or at
  once with no plist. Before that, both commands say it hasn't succeeded yet and
  return `0`, unless its last run failed.
- **An install that's still running** isn't an unfinished one. Both say another
  run is still working, and don't count it.
- **An update that's ready** makes `auto` return `1` when it can't install it,
  such as with no terminal. `status` returns `0`. `auto` installs one even with
  a standing problem, and still returns `1`.
- **A failed release lookup** makes both return `1`, and hides only whether the
  installed releases are still listed.
- **A missing topic file** isn't looked for by either, so it goes unnoticed
  until an alert is due. The daily check can't send that one, so it fails, and
  both then return `1` for the failed check (Tested 2027-01-02).
  [Issue 31](https://github.com/jjloneman/pam-duo-macos-updater/issues/31) makes
  the file itself count.
