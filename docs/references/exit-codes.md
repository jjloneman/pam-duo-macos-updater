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
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T11:10:28Z" }
verified:
  - { by: "human:jjloneman", at: "2026-11-11T22:29:32Z" }
  - { by: "human:jjloneman", at: "2026-12-27T18:23:39Z" }
  - { by: "human:jjloneman", at: "2026-12-31T06:05:58Z" }
  - { by: "human:jjloneman", at: "2027-01-01T09:04:12Z" }
  - { by: "human:jjloneman", at: "2027-01-02T11:35:24Z" }
---

# Exit codes

Read from the code imported in issue 2, on 2026-11-10 (Inference, from reading
the code, unless a row or section says Tested).

## The helper

`libexec/pam-duo-macos-updater-root` runs as root, through `sudo`, and swaps in
a verified module. Its exit status says what happened to the installed module.
**These numbers don't change**, because the script reads them. The helper names
them with `EXIT_*` constants.

| Status | Name                         | The module afterwards               | When                                                                                                                |
| -----: | :--------------------------- | :---------------------------------- | :------------------------------------------------------------------------------------------------------------------ |
|    `0` | `EXIT_PROVEN`                | The new one, proven                 | A Duo approval arrived through the new module before the timeout.                                                   |
|    `2` | `EXIT_REFUSED`               | Untouched                           | It refused before the swap: bad arguments, not root, the lock held, an unsafe config, no module, or a changed file. |
|    `3` | `EXIT_RESTORED`              | The old one, restored               | No approval arrived before the timeout.                                                                             |
|    `4` | `EXIT_RESTORED_AFTER_SIGNAL` | The old one, restored               | A hangup, interrupt or terminate signal arrived after the swap began, such as a closed terminal.                    |
|    `5` | `EXIT_RESTORE_FAILED`        | Unknown: **test `sudo` right away** | Restoring the old module failed, after a timeout, a signal, or an earlier install's leftover marker.                |

- **A refusal after the swap is still `2`:** if moving the new module into place
  fails, the old module is still the live one, so nothing changed.
- **Restoring first:** a marker left by an unfinished install makes the helper
  restore the old module before it swaps in the new one. Its checks on the
  arguments, root, the lock, the config and the installed module come first, and
  a refusal by one of those restores nothing. If the restore fails, it exits `5`
  without swapping.
- **Any other status** is unexpected, and the script says to test `sudo`.
- **Tested on 2026-12-30, in a sandbox and not as root:** the
  `test/root-helper-*.test.zsh` files check all five statuses, and the module
  and marker each one leaves. `test/helper-handoff.test.zsh` checks what the
  script says after `0`, `2`, `3` and `5`. A swap as root needs a real run.

## The script

`bin/pam-duo-macos-updater` runs as the user.

| Status | Meaning                                                                                                                                   |
| -----: | :---------------------------------------------------------------------------------------------------------------------------------------- |
|    `0` | The command did what it was asked, or there was nothing to do, such as `auto` on a Mac with no module. `--help` and `-h` print the usage. |
|    `1` | Something failed, and the script printed why. The daily `check` also sends an alert where it can.                                         |
|    `2` | Usage: no subcommand or an unknown one, an option it doesn't take, or an option before it. Nothing ran.                                   |

- **A helper failure becomes `1`:** the script maps the helper's status to a
  message, shows the last lines of the helper's log, and exits `1`.

### Standing problems

`auto` and `status` also run while something is already wrong. This is what each
returns today when that is the only problem and no update is ready. Tested on
2026-12-27, in a sandbox with stand-ins for launchd and the release lookup,
except a helper that differs from the repo's, which is Inference.

| Problem                                                                     | `auto` | `status` |
| :-------------------------------------------------------------------------- | -----: | -------: |
| The daily job isn't loaded, or hasn't succeeded for 3 days                  |    `1` |      `1` |
| An install never finished                                                   |    `0` |      `1` |
| The helper is missing, not safely owned by root, or differs from the repo's |    `0` |      `1` |
| An installed release is no longer listed                                    |    `0` |      `0` |
| An alert is standing, such as a failed check                                |    `0` |      `0` |
| The daily job's last run failed                                             |    `0` |      `0` |
| The ntfy topic file is missing                                              |    `0` |      `0` |
| OpenSSL's series is within 180 days of the end of its support, or past it   |    `0` |      `0` |
| The module is missing                                                       |    `0` |      `0` |
| The module's versions can't be read                                         |    `1` |      `1` |

- **A missing module hides everything else:** both commands stop there and
  return `0`, even with an unfinished install.
- **A job that has never succeeded** counts once its plist is 3 days old, or at
  once with no plist. Before that, both commands say it hasn't succeeded yet and
  return `0`.
- **An update that's ready** makes `auto` return `1` when it can't install it,
  such as with no terminal. `status` returns `0`.
- **A failed release lookup** makes both return `1`, and hides the warning about
  OpenSSL's series.
- **A `0` can be silent:** of the rows where it returns `0`, `auto` prints only
  the one about OpenSSL's series. `status` doesn't check for two of them:
  - a release that's no longer listed shows only once the daily check finds it,
    in its log lines or as a standing alert;
  - a missing topic file shows only in those log lines, and only when an alert
    was due.
- **This will change.**
  [Issue 33](https://github.com/jjloneman/pam-duo-macos-updater/issues/33) will
  make both commands report standing problems and return `1`. Its rules are in
  [What auto and status return for standing problems](../decisions/standing-problems.md).
