---
type: Reference
title: "Failure modes"
description:
  "What each module does when a command, file operation or signal fails, and
  what that leaves in place, one table per module."
tags:
  - error-handling
  - failure-modes
  - lock
  - pam
  - restore
  - root
  - signals
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-28T10:25:27Z" }
verified:
  - { by: "human:jjloneman", at: "2026-11-11T22:29:32Z" }
  - { by: "human:jjloneman", at: "2026-12-26T09:33:59Z" }
  - { by: "human:jjloneman", at: "2026-12-27T18:23:55Z" }
  - { by: "human:jjloneman", at: "2026-12-28T10:56:36Z" }
---

# Failure modes

One table per module, added as each one is converted. Each row is Inference,
from reading the code on 2026-11-11, unless it or its section says otherwise.
Linking each row to its test, or to its reason in `test/real-only.txt`, comes
with the harness split in issue 4.

## The helper

`libexec/pam-duo-macos-updater-root` swaps in a verified module as root. Its
exit codes are in [Exit codes](exit-codes.md). A failure before the swap
refuses, unless its row below says otherwise. Every failure after it restores.

| Step                       | Failure                                                                                          | What happens                                                                                                                                                                                                  |                             Exit |
| :------------------------- | :----------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------: |
| Arguments                  | Not three, a checksum that isn't 64 hex characters, or an empty or unexpected run ID             | Prints the usage                                                                                                                                                                                              |                              `2` |
| Root check                 | Not running as root                                                                              | Prints why                                                                                                                                                                                                    |                              `2` |
| Lock                       | `touch` fails on the lock file                                                                   | Stops                                                                                                                                                                                                         |                              `2` |
| Lock                       | Another install holds the lock                                                                   | Prints to try again in 3 minutes                                                                                                                                                                              |                              `2` |
| Duo config                 | Not `root:wheel` mode 600, or `stat` fails                                                       | Prints why                                                                                                                                                                                                    |                              `2` |
| Duo config                 | No `failmode = secure` line, or more than one `failmode` line                                    | Prints why                                                                                                                                                                                                    |                              `2` |
| Duo config                 | A line Duo can't read above `failmode = secure`, or an indented or overlong line that changes it | Nothing: the install carries on, though Duo then fails open. Tested on 2026-12-25; see [Why failmode must come before other settings](../decisions/failmode-position.md). Issue 25 makes the helper refuse it |                                — |
| OpenSSL folder             | Exists and isn't owned by root with mode 755                                                     | Prints why                                                                                                                                                                                                    |                              `2` |
| PAM config                 | No uncommented line names the module, or the file is missing                                     | Prints that Duo isn't turned on                                                                                                                                                                               |                              `2` |
| Installed module           | Missing                                                                                          | Prints to see the playbook                                                                                                                                                                                    |                              `2` |
| Leftover swapped marker    | An earlier install never finished                                                                | Restores the last proven module first, then carries on                                                                                                                                                        |                                — |
| Leftover swapped marker    | That restore fails                                                                               | Prints `RESTORE FAILED` and keeps the marker                                                                                                                                                                  |                              `5` |
| Staging copy               | `install` fails                                                                                  | Stops before anything live changes                                                                                                                                                                            |                              `2` |
| Staging copy               | Its checksum doesn't match, or `shasum` fails                                                    | Removes the copy and prints that the module changed                                                                                                                                                           |                              `2` |
| Keeping the working module | `cp -p` fails                                                                                    | Stops before anything live changes                                                                                                                                                                            |                              `2` |
| Pending marker             | Can't be written                                                                                 | Stops before anything live changes                                                                                                                                                                            |                              `2` |
| Swap                       | `mv` fails                                                                                       | Clears the trap and the marker, and prints why                                                                                                                                                                |                              `2` |
| Waiting for proof          | A hangup, interrupt or terminate signal                                                          | Restores the last proven module                                                                                                                                                                               |                              `4` |
| Waiting for proof          | No approval within 180 seconds                                                                   | Restores the last proven module                                                                                                                                                                               |                              `3` |
| Restore                    | `cp -p` or `mv` fails                                                                            | Prints `RESTORE FAILED` and keeps the swapped marker, so the daily check alerts                                                                                                                               |                              `5` |
| Writing the run ID         | Fails after the swap                                                                             | Ignores signals, prints why and restores the last proven module, as the proof could never start. The script reports this exit as no Duo approval arriving, so the reason is only in the helper\'s output      | `3`, or `5` if the restore fails |

## The daily check

`bin/pam-duo-macos-updater check` takes no lock, so it can overlap an update or
another check. These rows cover only that, and were Tested on 2026-12-27, with
stand-ins for the release lookup, the alert's send and the update. Issue 5 will
make the check wait; see
[Why the daily check waits for an update](../decisions/check-during-build.md).

| Step                      | Failure                                                    | What happens                                                                                                                         | Exit |
| :------------------------ | :--------------------------------------------------------- | :----------------------------------------------------------------------------------------------------------------------------------- | ---: |
| Alerting                  | Another check is running                                   | Both send the same alert                                                                                                             |  `0` |
| Install-interrupted alert | An install is waiting for its proof                        | Alerts that an install didn't finish, though it may be healthy, and `status` shows that alert as standing until the next daily check |  `0` |
| Update-ready alert        | An update ends after the check read the installed versions | Alerts that the update just installed is ready, and `status` shows that alert as standing until the next daily check                 |  `0` |

## The modules in `lib/`

`bin/pam-duo-macos-updater` loads these, and they run as the user. Each row was
Tested on 2026-12-28, by the module's own test or by a probe, unless it says
otherwise. The last column is what the function returns, and the script exits
`1` after anything but a `0`.

A function called with the wrong number of arguments prints what it needs and
returns `1`, or `2` from `to_seconds`.

### Loading them

| Step        | Failure                                                                    | What happens                                                                                                                                        | Exit |
| :---------- | :------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------- | ---: |
| Each module | Missing, has a syntax error, or stops partway                              | Prints which, and stops before making any folder. The daily check can't alert, so it shows only in its log, and once `auto` or `status` is next run |  `1` |
| Each module | Cut short between two statements, so it loads but later functions are gone | Carries on until something calls a missing function                                                                                                 |    — |

### `lib/alerts.zsh`

| Step           | Failure                                            | What happens                                                                                                                 | Returns |
| :------------- | :------------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------- | ------: |
| Repeat marker  | Empty, or not a number                             | Prints zsh's own error, and sends again. Issue 31 checks it first                                                            |     `0` |
| Repeat marker  | Holds a time in the future                         | Stays quiet until that time has passed. Issue 31 checks it first                                                             |     `0` |
| Topic file     | Missing or unreadable                              | Prints why, and sends nothing                                                                                                |     `1` |
| Send           | `curl` fails                                       | Prints why, and leaves the marker alone, so the next check tries again                                                       |     `1` |
| Send           | ntfy refuses it with an error `curl` doesn't retry | Can record it as sent, as some versions of `curl` then exit `0`. Inference here, from issue 96, which tested it and fixes it |     `0` |
| Writing marker | The state folder is gone or can't be written       | The alert was sent, and is sent again at the next check                                                                      |     `1` |

### `lib/daily_check.zsh`

| Step            | Failure                                       | What happens                                                                                                 | Returns |
| :-------------- | :-------------------------------------------- | :----------------------------------------------------------------------------------------------------------- | ------: |
| Module          | Missing                                       | Prints that Duo can't be approving `sudo`, and looks nothing up                                              |     `1` |
| Release lookup  | Fails, or the module's versions can't be read | Skips every alert, an unfinished install's and the helper's included. Issue 26 makes it send those two first |     `1` |
| Any one alert   | Can't be sent                                 | Tries the rest, then fails                                                                                   |     `1` |
| Clearing alerts | `rm` fails                                    | Carries on, and `status` keeps showing the alert. Inference                                                  |     `0` |

### `lib/downloads.zsh`

| Step               | Failure                                             | What happens                                                                                                                       | Returns |
| :----------------- | :-------------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------- | ------: |
| Tarball            | The download fails                                  | Prints the URL. Whatever arrived stays in the build folder, which the script removes as it exits                                   |     `1` |
| Tarball            | Its checksum can't be calculated                    | Prints which file                                                                                                                  |     `1` |
| Tarball            | Its checksum doesn't match                          | Deletes it, and prints both checksums                                                                                              |     `1` |
| Duo's checksum     | The page can't be read, or doesn't list the version | Prints which                                                                                                                       |     `1` |
| OpenSSL's checksum | GitHub can't be read, or lists none                 | Prints which                                                                                                                       |     `1` |
| OpenSSL's checksum | Homebrew has the same version, but not the checksum | Prints that they differ                                                                                                            |     `1` |
| OpenSSL's checksum | Homebrew is missing, fails, or has another version  | Uses GitHub's alone, and doesn't say so. See [What confirms OpenSSL's download](../decisions/openssl-checksum.md) for what changes |     `0` |

### `lib/durations.zsh`

| Step       | Failure                                                                    | What happens                           | Returns |
| :--------- | :------------------------------------------------------------------------- | :------------------------------------- | ------: |
| Converting | An unknown unit, or a value that isn't a whole number or is over 12 digits | Prints which word, and prints no total |     `2` |

### `lib/logging.zsh`

| Step       | Failure                  | What happens                                                      | Returns |
| :--------- | :----------------------- | :---------------------------------------------------------------- | ------: |
| `fail`     | Called inside `$( )`     | Prints the reason, but the daily check's alert can't include it   |     `1` |
| Build step | The command fails        | Prints the last 20 lines of the log, and where it is              |     `1` |
| Build step | Its folder is missing    | Never runs the command, and prints the same                       |     `1` |
| Build step | The log can't be written | Never runs the command, and prints zsh's own error, then the same |     `1` |

### `lib/pam_module.zsh`

| Step             | Failure                 | What happens                                                | Returns |
| :--------------- | :---------------------- | :---------------------------------------------------------- | ------: |
| Reading a module | `strings` can't read it | Prints which file                                           |     `1` |
| OpenSSL version  | None, or more than one  | Prints what it found, and leaves both versions as they were |     `1` |
| Duo version      | None, or more than one  | Prints what it found, with OpenSSL's version already set    |     `1` |

### `lib/paths.zsh`

| Step      | Failure                 | What happens                                | Returns |
| :-------- | :---------------------- | :------------------------------------------ | ------: |
| Durations | One can't be worked out | Stops loading, so the script stops as above |     `1` |

### `lib/releases.zsh`

| Step               | Failure                                                                       | What happens                                                                                   | Returns |
| :----------------- | :---------------------------------------------------------------------------- | :--------------------------------------------------------------------------------------------- | ------: |
| Installed versions | Can't be read                                                                 | Stops before any lookup                                                                        |     `1` |
| Release list       | Can't be fetched, isn't what's expected, or has no full release in the series | Prints whose, and leaves that product's versions as they were                                  |     `1` |
| Cutoff             | `date` fails                                                                  | Uses a time before every release, so none is eligible                                          |     `0` |
| Choosing a target  | zsh's `is-at-least` can't load                                                | Prints zsh's own error, and picks the eligible version even when it's older. Issue 32 fixes it |     `0` |
| End of the series  | `date` can't read the day it ends                                             | Says the series is ending, years early. Issue 35 fixes it                                      |     `0` |

### `lib/reports.zsh`

| Step           | Failure                                 | What happens                                                           | Returns |
| :------------- | :-------------------------------------- | :--------------------------------------------------------------------- | ------: |
| Held release   | `date` can't read when it was published | Prints its own error, then the line with no day in it, and carries on  |     `0` |
| Helper failure | The install's log is missing            | Prints how the install ended, then `tail`'s own error, and still fails |     `1` |
