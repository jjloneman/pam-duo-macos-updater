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
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T13:47:46Z" }
verified:
  - { by: "human:jjloneman", at: "2026-11-11T22:29:32Z" }
  - { by: "human:jjloneman", at: "2026-12-26T09:33:59Z" }
  - { by: "human:jjloneman", at: "2026-12-27T18:23:55Z" }
  - { by: "human:jjloneman", at: "2026-12-28T10:56:36Z" }
  - { by: "human:jjloneman", at: "2026-12-28T13:58:43Z" }
  - { by: "human:jjloneman", at: "2026-12-28T17:52:37Z" }
  - { by: "human:jjloneman", at: "2026-12-31T06:05:58Z" }
  - { by: "human:jjloneman", at: "2027-01-01T09:04:12Z" }
  - { by: "human:jjloneman", at: "2027-01-02T11:35:24Z" }
  - { by: "human:jjloneman", at: "2027-01-02T12:35:34Z" }
  - { by: "human:jjloneman", at: "2027-01-02T15:29:41Z" }
---

# Failure modes

One table per module, added as each one is converted. Each row is Inference,
from reading the code on 2026-11-11, unless it or its section says otherwise.
Linking each row to its test, or to its reason in `test/real-only.txt`, comes
with issue 112.

## The helper

`libexec/pam-duo-macos-updater-root` swaps in a verified module as root. Its
exit codes are in [Exit codes](exit-codes.md). A failure before the swap
refuses, unless its row below says otherwise. Every failure after it restores.

Every row was Tested on 2026-12-30, unless it gives another date, by running a
copy of the helper in a sandbox as a normal user, with stand-ins for the tools
it calls and a wait of 3 seconds rather than 180. The exception is the four Duo
config rows tested on 2026-12-28, which ran that check on its own. That the
helper then exits `2` was tested for a second `failmode` line and for a lone
`failmode = safe`, and is read from the code for the rest.

| Step                             | Failure                                                                                                                                         | What happens                                                                                                                                                                                                                                                                                                                                                                                            |                             Exit |
| :------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------: |
| Arguments                        | Not three, a checksum that isn't 64 hex characters, or an empty or unexpected run ID                                                            | Prints the usage                                                                                                                                                                                                                                                                                                                                                                                        |                              `2` |
| Root check                       | Not running as root                                                                                                                             | Prints why                                                                                                                                                                                                                                                                                                                                                                                              |                              `2` |
| Lock                             | `touch` fails on the lock file                                                                                                                  | Stops                                                                                                                                                                                                                                                                                                                                                                                                   |                              `2` |
| Lock                             | Another install holds the lock                                                                                                                  | Prints to try again in 3 minutes                                                                                                                                                                                                                                                                                                                                                                        |                              `2` |
| Leftover swapped marker          | An earlier install never finished                                                                                                               | Restores the last proven module, then carries on. Only the arguments, root and lock rows above come first, so a refusal below leaves the proven module live and no marker. Tested on 2027-01-02                                                                                                                                                                                                         |                                — |
| Leftover swapped marker          | That restore fails                                                                                                                              | Prints `RESTORE FAILED` and keeps the marker                                                                                                                                                                                                                                                                                                                                                            |                              `5` |
| Duo config                       | Not `root:wheel` mode 600, or `stat` fails                                                                                                      | Prints why                                                                                                                                                                                                                                                                                                                                                                                              |                              `2` |
| Duo config                       | No `failmode = secure` line, or more than one `failmode` line                                                                                   | Prints why. Tested on 2026-12-28                                                                                                                                                                                                                                                                                                                                                                        |                              `2` |
| Duo config                       | Anything above `failmode = secure` but `ikey`, `skey`, `host`, comments, blank lines and section headers, as Duo could stop there and fail open | Prints what may be above it. Tested on 2026-12-28; see [Why failmode must come before other settings](../decisions/failmode-position.md)                                                                                                                                                                                                                                                                |                              `2` |
| Duo config                       | An indented line, or one of 199 bytes or more, which Duo could read as another `failmode`                                                       | Prints what every line needs. Tested on 2026-12-28                                                                                                                                                                                                                                                                                                                                                      |                              `2` |
| Duo config                       | `grep` can't read it, or fails                                                                                                                  | Prints the reason for the check that failed, and `grep`'s own error if it gave one. Tested on 2026-12-28                                                                                                                                                                                                                                                                                                |                              `2` |
| OpenSSL folder                   | Exists and isn't owned by root with mode 755                                                                                                    | Prints why                                                                                                                                                                                                                                                                                                                                                                                              |                              `2` |
| PAM config                       | No uncommented line names the module, or the file is missing                                                                                    | Prints that Duo isn't turned on                                                                                                                                                                                                                                                                                                                                                                         |                              `2` |
| Installed module                 | Missing                                                                                                                                         | Prints to see the playbook. After an unfinished install, the restore above has already put one back, so it carries on. Tested on 2027-01-02                                                                                                                                                                                                                                                             |                              `2` |
| Staging copy                     | `install` fails                                                                                                                                 | Removes the copy, and stops before anything live changes. Tested on 2027-01-02                                                                                                                                                                                                                                                                                                                          |                              `2` |
| Staging copy                     | Its checksum doesn't match, or `shasum` fails                                                                                                   | Removes the copy and prints that the module changed                                                                                                                                                                                                                                                                                                                                                     |                              `2` |
| Staging copy                     | A terminate signal, which nothing traps before the swap                                                                                         | Ends at once, with the old module live and no marker. The staged copy is left behind, which issue 28 fixes                                                                                                                                                                                                                                                                                              |                            `143` |
| Keeping the working module       | `cp -p` fails                                                                                                                                   | Removes the staged copy, and stops before anything live changes. Tested on 2027-01-02                                                                                                                                                                                                                                                                                                                   |                              `2` |
| Flushing the kept module to disk | `sync` fails                                                                                                                                    | Removes the staged copy, and stops before anything live changes, with no marker. Tested on 2027-01-02                                                                                                                                                                                                                                                                                                   |                              `2` |
| Flushing the kept module to disk | A terminate signal                                                                                                                              | Ends at once, with the old module live and no marker. The staged copy is left behind, which issue 28 fixes. Tested on 2027-01-02                                                                                                                                                                                                                                                                        |                            `143` |
| Pending marker                   | Can't be written                                                                                                                                | Clears the trap, the marker and the staged copy, and prints why, as when `mv` fails. Tested on 2027-01-02                                                                                                                                                                                                                                                                                               |                              `2` |
| Flushing the marker to disk      | `sync` fails                                                                                                                                    | Clears the trap, the marker and the staged copy, and prints why, as when `mv` fails. Tested on 2027-01-02                                                                                                                                                                                                                                                                                               |                              `2` |
| Flushing the marker to disk      | A terminate signal                                                                                                                              | Restores the last proven module, once the flush ends. Tested on 2027-01-02                                                                                                                                                                                                                                                                                                                              |                              `4` |
| Flushing the marker to disk      | Killed outright                                                                                                                                 | Leaves the old module live with a pending marker, so the daily check alerts though `sudo` still uses the proven one. Tested on 2027-01-02                                                                                                                                                                                                                                                               |                            `137` |
| Any flush                        | `sync` never returns, such as on a disk that stopped answering                                                                                  | Waits with the proven module live. In the first, and after restoring an earlier install, a signal ends it at once. In the second, signals wait too, as zsh runs a trap only once a command returns. After any other restore they're ignored or wait, and only a forced kill ends it. Inference, from a probe of a trap on 2027-01-02                                                                    |                                — |
| Either flush before the swap     | The two take over 30 seconds between them                                                                                                       | The script stops waiting and asks for no second approval, but the helper still swaps, and restores at its own limit. Issue 29 fixes it, as under [the install](#libinstallzsh). Inference: a flush took 0.06 seconds on the Mac tested                                                                                                                                                                  |                              `3` |
| Swap                             | `mv` fails                                                                                                                                      | Clears the trap, the marker and the staged copy, and prints why. Tested on 2027-01-02                                                                                                                                                                                                                                                                                                                   |                              `2` |
| Swap                             | A terminate signal as the module lands                                                                                                          | Restores the last proven module                                                                                                                                                                                                                                                                                                                                                                         |                              `4` |
| Waiting for proof                | A hangup, interrupt or terminate signal                                                                                                         | Restores the last proven module                                                                                                                                                                                                                                                                                                                                                                         |                              `4` |
| Waiting for proof                | A quit signal                                                                                                                                   | Takes no notice, and keeps waiting                                                                                                                                                                                                                                                                                                                                                                      |                                — |
| Waiting for proof                | Killed outright                                                                                                                                 | Leaves the unproven module live, with the swapped marker, so the daily check alerts. The marker is still there after a restart, and the next install restores first. Tested on 2027-01-02, with `/var/run` emptied in place of a restart                                                                                                                                                                |                            `137` |
| Waiting for proof                | The Mac loses power                                                                                                                             | The same as being killed outright, as both the marker and the kept module were flushed first. Inference: nothing here tests a real power loss, and macOS says `sync` may return before everything is written                                                                                                                                                                                            |                                — |
| Waiting for proof                | No approval within 180 seconds                                                                                                                  | Restores the last proven module                                                                                                                                                                                                                                                                                                                                                                         |                              `3` |
| Restore                          | A signal arrives during it                                                                                                                      | Finishes the restore, unless the same signal comes twice and also reaches `cp` or `mv`, which issue 28 found makes the restore fail with `5`                                                                                                                                                                                                                                                            |   `3` or `4`, by what started it |
| Restore                          | `cp -p` or `mv` fails                                                                                                                           | Prints `RESTORE FAILED` and keeps the swapped marker, so the daily check alerts. It can leave `pam_duo.so.new`, maybe cut short, which the next install overwrites. Tested on 2027-01-02, for `mv`. After a repair by hand, remove `/usr/local/lib/pam/pam_duo.so.swapped` too, as a restart doesn't, and the next install, even one that's then refused, would put the backup over the repaired module |                              `5` |
| Restore                          | Its `sync` fails, once the module is back                                                                                                       | Takes no notice, as the proven module is live. After restoring an earlier install, the new one carries on and ends with its own status. Inference, from reading the code on 2027-01-02                                                                                                                                                                                                                  |   `3` or `4`, by what started it |
| Writing the run ID               | Fails after the swap                                                                                                                            | Ignores signals, prints why and restores the last proven module, as the proof could never start. The script reports this exit as no Duo approval arriving, so the reason is only in the helper\'s output                                                                                                                                                                                                | `3`, or `5` if the restore fails |

## The daily check

`bin/pam-duo-macos-updater check` takes the lock before it reads anything, so it
never overlaps an update or another check. See
[Why the daily check waits for an update](../decisions/check-during-build.md)
for what happened before it did. Both were Tested on 2027-01-01, in two halves:
a shorter wait for a real lock in `test/lock.test.zsh`, and the alert, with a
stand-in for the lock, in `test/daily-run.test.zsh`.

| Step | Failure                                  | What happens                                                   | Exit |
| :--- | :--------------------------------------- | :------------------------------------------------------------- | ---: |
| Lock | Another run still holds it after an hour | Alerts that the daily check failed, and why, and reads nothing |  `1` |
| Lock | It can't be created or taken             | The same                                                       |  `1` |

## The modules in `lib/`

`bin/pam-duo-macos-updater` loads these, and they run as the user. Each row was
Tested on 2026-12-28, by the module's own test or by a probe, unless it says
otherwise. Those on waiting, options, release pages, Touch ID, free space and
folders left behind were Tested on 2027-01-01, and those on standing problems
and the last check on 2027-01-02. The last column is what the function returns,
and the script exits `1` after anything but a `0`.

A function called with the wrong number of arguments prints what it needs and
returns `1`, or `2` from `to_seconds`.

### Loading them

| Step        | Failure                                                                    | What happens                                                                                                                                        | Exit |
| :---------- | :------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------- | ---: |
| Each module | Missing, has a syntax error, or stops partway                              | Prints which, and stops before making any folder. The daily check can't alert, so it shows only in its log, and once `auto` or `status` is next run |  `1` |
| Each module | Cut short between two statements, so it loads but later functions are gone | Carries on until something calls a missing function                                                                                                 |    — |

### The script itself

| Step                  | Failure                                                     | What happens                                                                                                                                                | Exit |
| :-------------------- | :---------------------------------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------- | ---: |
| State and log folders | Can't be created                                            | Prints `mkdir`'s own error, then both paths, and runs nothing                                                                                               |  `1` |
| Options               | No subcommand, an unknown one, or an option it doesn't take | Prints the usage, after any option it refused and its subcommand, and runs nothing, though the folders above are already made. Issue 38 changes that        |  `2` |
| Options               | One comes before the subcommand                             | Prints to put the subcommand first, and makes no folders                                                                                                    |  `2` |
| Lock                  | Its file can't be created                                   | Prints which file                                                                                                                                           |  `1` |
| Lock                  | Another run holds it                                        | Says it's waiting, for up to an hour in `check` and 5 minutes in the rest, then prints that another run still holds it                                      |  `1` |
| Lock                  | It can't be taken for any other reason                      | Prints which file, without waiting                                                                                                                          |  `1` |
| Cleaning up           | The script ends, by itself or on a failure                  | Removes the build folder, and only one of its own                                                                                                           |    — |
| Cleaning up           | The script is killed by a signal                            | Can leave the build folder behind, which the next build removes, and reports nothing about an install under way. Inference, from issue 46, which decides it |    — |

### `lib/alerts.zsh`

| Step           | Failure                                            | What happens                                                                                                                 | Returns |
| :------------- | :------------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------- | ------: |
| Repeat marker  | Empty, or not a number                             | Prints zsh's own error, and sends again. Issue 31 checks it first                                                            |     `0` |
| Repeat marker  | Holds a time in the future                         | Stays quiet until that time has passed. Issue 31 checks it first                                                             |     `0` |
| Topic file     | Missing or unreadable                              | Prints why, and sends nothing                                                                                                |     `1` |
| Send           | `curl` fails                                       | Prints why, and leaves the marker alone, so the next check tries again                                                       |     `1` |
| Send           | ntfy refuses it with an error `curl` doesn't retry | Can record it as sent, as some versions of `curl` then exit `0`. Inference here, from issue 96, which tested it and fixes it |     `0` |
| Writing marker | The state folder is gone or can't be written       | The alert was sent, and is sent again at the next check                                                                      |     `1` |

### `lib/build.zsh`

| Step                  | Failure                                                    | What happens                                                                    | Returns |
| :-------------------- | :--------------------------------------------------------- | :------------------------------------------------------------------------------ | ------: |
| What a build needs    | Not an arm64 Mac, no Command Line Tools, or a tool missing | Prints which, before taking the lock or downloading anything                    |     `1` |
| Folders left behind   | One can't be removed                                       | Prints which, and carries on. A link named like one is left alone               |     `0` |
| Free space            | Under 2 GB, once those folders are gone                    | Prints how much is free, before downloading anything                            |     `1` |
| Free space            | `df` fails or prints nothing                               | Refuses, but says no number of GB is free. Issue 35 checks it first             |     `1` |
| Free space            | `df` prints something that isn't a number                  | Prints zsh's own error, and lets the build start. Issue 35 checks it first      |     `0` |
| Pruning old logs      | One can't be deleted                                       | Prints `rm`'s own error, and carries on                                         |     `0` |
| Build folder          | Can't be created                                           | Prints where, before looking anything up                                        |     `1` |
| Any step after that   | Fails                                                      | Stops there. The log stays, and the script removes the build folder as it exits |     `1` |
| Collecting the module | Every step passed, but there is no `pam_duo.so`            | Prints that, and where the log is                                               |     `1` |

### `lib/daily_check.zsh`

| Step                | Failure                                       | What happens                                                                                                                                                                                                         | Returns |
| :------------------ | :-------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------: |
| Module              | Missing                                       | Prints that Duo can't be approving `sudo`, and looks nothing up                                                                                                                                                      |     `1` |
| Release lookup      | Fails, or the module's versions can't be read | Skips every alert, an unfinished install's and the helper's included. Issue 26 makes it send those two first                                                                                                         |     `1` |
| Any one alert       | Can't be sent                                 | Tries the rest, then fails                                                                                                                                                                                           |     `1` |
| Clearing alerts     | `rm` fails                                    | Carries on, and `status` keeps showing the alert. Inference                                                                                                                                                          |     `0` |
| The whole check     | Fails, for any reason above                   | Alerts that the daily check failed, with the last reason printed, at most every 20 hours, and leaves the time of the last success alone. Records the failure too, so `auto` and `status` fail until a check succeeds |     `1` |
| Recording a failure | The state folder can't be written             | Prints `touch`'s own error, and still alerts. launchd's own record of the run still shows `auto` and `status` that it failed. Inference                                                                              |     `1` |
| Recording a success | The state folder can't be written             | Prints zsh's own error and still returns `0`, so `auto` and `status` warn once the last success is 3 days old                                                                                                        |     `0` |

### `lib/downloads.zsh`

| Step               | Failure                                                   | What happens                                                                                                                       | Returns |
| :----------------- | :-------------------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------- | ------: |
| Tarball            | The download fails                                        | Prints the URL. Whatever arrived stays in the build folder, which the script removes as it exits                                   |     `1` |
| Tarball            | Its checksum can't be calculated                          | Prints which file                                                                                                                  |     `1` |
| Tarball            | Its checksum doesn't match                                | Deletes it, and prints both checksums                                                                                              |     `1` |
| Duo's checksum     | The page can't be read, or doesn't list the version       | Prints which                                                                                                                       |     `1` |
| OpenSSL's checksum | GitHub can't be read, or lists none                       | Prints which                                                                                                                       |     `1` |
| OpenSSL's checksum | Homebrew has the same version, but not the checksum       | Prints that they differ                                                                                                            |     `1` |
| OpenSSL's checksum | Homebrew is missing, fails, or has another version        | Uses GitHub's alone, and doesn't say so. See [What confirms OpenSSL's download](../decisions/openssl-checksum.md) for what changes |     `0` |
| Release pages      | One can't be read, or isn't a list                        | Stops there, and prints none of the earlier ones                                                                                   |     `1` |
| Release pages      | The newest 2,000 releases don't include the installed one | Prints that, rather than call it gone                                                                                              |     `1` |

### `lib/durations.zsh`

| Step       | Failure                                                                    | What happens                           | Returns |
| :--------- | :------------------------------------------------------------------------- | :------------------------------------- | ------: |
| Converting | An unknown unit, or a value that isn't a whole number or is over 12 digits | Prints which word, and prints no total |     `2` |

### `lib/helper.zsh`

| Step                | Failure                                                                                   | What happens                                                                 | Returns |
| :------------------ | :---------------------------------------------------------------------------------------- | :--------------------------------------------------------------------------- | ------: |
| Checking the helper | Missing, not owned by root with mode 755, its folder isn't, or it differs from the repo's | Prints which. A build that would install, `auto` and `status` all fail on it |     `1` |
| Installing it       | No terminal, or the repo's copy is missing                                                | Prints which, before any `sudo`                                              |     `1` |
| Installing it       | The approval is refused, or `install` can't make the folder or copy the file              | Prints which, and never says it installed anything                           |     `1` |
| Checking the result | What's in place isn't the repo's copy                                                     | Prints that it differs, though the approval was used                         |     `1` |

### `lib/install.zsh`

| Step                 | Failure                                                                    | What happens                                                                                                                                                                                            | Returns |
| :------------------- | :------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------: |
| Touch ID             | It could pass the proof, or there's no telling, as `lib/touch_id.zsh` says | Stops before asking for an approval                                                                                                                                                                     |     `1` |
| Checksum             | The new module can't be read                                               | Stops before asking for an approval                                                                                                                                                                     |     `1` |
| First approval       | Refused                                                                    | Prints that nothing was installed. The helper never starts                                                                                                                                              |     `1` |
| Waiting for the swap | The helper ends first, or marks another run's swap                         | Never asks for the second approval, and reports how the helper ended. It's a failure even if the helper ended with `0`                                                                                  |     `1` |
| Waiting for the swap | The swap hasn't landed after 30 seconds                                    | Looks once more, then waits for the helper to end and fails the same way. If the helper swaps later, no second approval is asked for, so it restores the old module at its own limit. Issue 29 fixes it |     `1` |
| Second approval      | Refused                                                                    | Prints that it waits for the rollback, then reports how the helper ended                                                                                                                                |     `1` |
| Checking the result  | The module in place can't be read, or isn't the one verified               | Prints to test `sudo`, or which file it couldn't read, though the helper reported success                                                                                                               |     `1` |

### `lib/launchd.zsh`

| Step               | Failure                                                                                                 | What happens                                                                                                             |    Returns |
| :----------------- | :------------------------------------------------------------------------------------------------------ | :----------------------------------------------------------------------------------------------------------------------- | ---------: |
| Folders or plist   | Can't be made or written                                                                                | Prints the command's or zsh's own error. The job already loaded is left alone                                            |        `1` |
| Checking the plist | It's invalid                                                                                            | Prints which file. The old job is already unloaded and its plist replaced, so no daily job is left. Issue 34 fixes it    |        `1` |
| Loading the job    | launchd refuses it                                                                                      | Prints which file, with no daily job left, as above                                                                      |        `1` |
| Is it watching?    | The job isn't loaded                                                                                    | Warns, and says how to fix it                                                                                            |        `1` |
| Is it watching?    | The last check failed, by its own record or launchd's, and none has succeeded since                     | Warns, and says to run a check                                                                                           |        `1` |
| Is it watching?    | launchd's last run failed, and the success marker or `check.log` can't show when a check last succeeded | The same, as it can't tell that one has                                                                                  |        `1` |
| Is it watching?    | The last success is over 3 days old, or there has been none since the plist was written that long ago   | Warns, with the date if there is one                                                                                     |        `1` |
| Is it watching?    | The success marker is empty or isn't a number                                                           | Prints zsh's own error, and counts the job as working. Issue 31 checks it first                                          |        `0` |
| Is it watching?    | The success marker can't be read                                                                        | Counts it as never having succeeded. It passes, with a note, only while the plist is under 3 days old. Tested 2026-12-28 | `0` or `1` |

### `lib/logging.zsh`

| Step       | Failure                  | What happens                                                      | Returns |
| :--------- | :----------------------- | :---------------------------------------------------------------- | ------: |
| `fail`     | Called inside `$( )`     | Prints the reason, but the daily check's alert can't include it   |     `1` |
| Build step | The command fails        | Prints the last 20 lines of the log, and where it is              |     `1` |
| Build step | Its folder is missing    | Never runs the command, and prints the same                       |     `1` |
| Build step | The log can't be written | Never runs the command, and prints zsh's own error, then the same |     `1` |

### `lib/pam_module.zsh`

| Step             | Failure                                          | What happens                                                | Returns |
| :--------------- | :----------------------------------------------- | :---------------------------------------------------------- | ------: |
| Reading a module | `strings` can't read it                          | Prints which file                                           |     `1` |
| OpenSSL version  | None, or more than one                           | Prints what it found, and leaves both versions as they were |     `1` |
| Duo version      | None named `pam_duo/<version>`, or more than one | Prints what it found, with OpenSSL's version already set    |     `1` |

### `lib/paths.zsh`

| Step      | Failure                 | What happens                                | Returns |
| :-------- | :---------------------- | :------------------------------------------ | ------: |
| Durations | One can't be worked out | Stops loading, so the script stops as above |     `1` |

### `lib/releases.zsh`

| Step               | Failure                                                                       | What happens                                                                                     | Returns |
| :----------------- | :---------------------------------------------------------------------------- | :----------------------------------------------------------------------------------------------- | ------: |
| Installed versions | Can't be read                                                                 | Stops before any lookup                                                                          |     `1` |
| Release list       | Can't be fetched, isn't what's expected, or has no full release in the series | Prints whose, and leaves that product's versions as they were                                    |     `1` |
| Cutoff             | `date` fails                                                                  | Uses a time before every release, so none is eligible                                            |     `0` |
| Choosing a target  | zsh's `is-at-least` can't load                                                | Prints zsh's own error, and picks the eligible version even when it's older. Issue 32 fixes it   |     `0` |
| End of the series  | `date` can't read the day it ends                                             | Warns that the series is ending, years early, which fails `auto` and `status`. Issue 35 fixes it |     `1` |

### `lib/reports.zsh`

| Step           | Failure                                 | What happens                                                           | Returns |
| :------------- | :-------------------------------------- | :--------------------------------------------------------------------- | ------: |
| Held release   | `date` can't read when it was published | Prints its own error, then the line with no day in it, and carries on  |     `0` |
| Helper failure | The install's log is missing            | Prints how the install ended, then `tail`'s own error, and still fails |     `1` |

### `lib/standing_problems.zsh`

`auto` and `status` both run these.

| Step               | Failure                                                              | What happens                                               | Returns |
| :----------------- | :------------------------------------------------------------------- | :--------------------------------------------------------- | ------: |
| Any one check      | Finds a problem                                                      | Prints it, and runs the rest, before anything is looked up |     `1` |
| Module             | Missing, where the daily job was set up or an install never finished | Warns that Duo can't be approving `sudo`                   |     `1` |
| Install marker     | An install didn't finish                                             | Warns to test `sudo`                                       |     `1` |
| Install marker     | Another run holds the lock                                           | Prints that it's too soon to tell, after waiting a second  |     `0` |
| Install marker     | The lock's file is missing or can't be opened                        | Counts as no other run, so it warns                        |     `1` |
| Installed releases | One is no longer listed                                              | Warns, and names it                                        |     `1` |

### `lib/status.zsh`

| Step                               | Failure                                                           | What happens                                                              | Returns |
| :--------------------------------- | :---------------------------------------------------------------- | :------------------------------------------------------------------------ | ------: |
| Any one part                       | Fails: the module's versions, the releases, or a standing problem | Prints why, reports the rest, then fails                                  |     `1` |
| Module                             | Missing, on a Mac that doesn't use Duo                            | Prints that, and nothing else                                             |     `0` |
| Module                             | Missing anywhere else                                             | Warns, looks nothing up, reports the rest, then fails                     |     `1` |
| Module                             | Its versions can't be read                                        | Prints why once, looks nothing up, reports the rest, then fails           |     `1` |
| The job's state, and the log's end | launchd doesn't know the job, or there's no log                   | Leaves those lines out. The job not being loaded still fails it, as above |       — |

### `lib/terminal.zsh`

It only asks whether input is a terminal, and runs nothing that can fail.

### `lib/touch_id.zsh`

An install asks this before it builds anything, and again before its first
approval.

| Step     | Failure                                                                                                           | What happens                                                     | Returns |
| :------- | :---------------------------------------------------------------------------------------------------------------- | :--------------------------------------------------------------- | ------: |
| Touch ID | It's set up for `sudo`, in its own configs or one they include, and Apple's module wouldn't stay out of the proof | Prints to comment it out, and in which files, or to update macOS |     `1` |
| Touch ID | One of those configs is there, but can't be read, where Apple's module wouldn't stay out                          | Prints which file                                                |     `1` |

### `lib/update.zsh`

| Step             | Failure                                                                                                     | What happens                                                                                                                                                        |                               Returns |
| :--------------- | :---------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------: |
| Module           | Missing                                                                                                     | `auto` stops quietly on a Mac that doesn't use Duo, and anywhere else reports the standing problems, then fails. `build` and `rebuild` print to follow the playbook | `0` from `auto` with no Duo, else `1` |
| Standing problem | There is one                                                                                                | `auto` warns, does everything else, then fails                                                                                                                      |                                   `1` |
| Release lookup   | Fails                                                                                                       | Stops before building                                                                                                                                               |                                   `1` |
| Installing       | No terminal, something a build needs is missing, the helper isn't current, or Touch ID could pass the proof | Prints which, before taking the lock                                                                                                                                |                                   `1` |
| Lock             | Another run holds it for 5 minutes                                                                          | Prints that, and builds nothing                                                                                                                                     |                                   `1` |
| After waiting    | The other run already installed the update                                                                  | Prints that, and builds nothing, unless `--reinstall` was given                                                                                                     |                                   `0` |
| After waiting    | The other run's install never finished                                                                      | Prints to run `status` and test `sudo`, and builds nothing                                                                                                          |                                   `1` |
| Build or install | Fails                                                                                                       | Stops there, and leaves the update-ready alert standing                                                                                                             |                                   `1` |

### `lib/verify.zsh`

| Step                         | Failure                                                            | What happens                                                                                      | Returns |
| :--------------------------- | :----------------------------------------------------------------- | :------------------------------------------------------------------------------------------------ | ------: |
| Any check                    | Finds something wrong                                              | Prints what, and skips the checks after it, so a module is loaded only once nothing else is wrong |     `1` |
| Libraries, and built-in text | `otool` or `strings` fails                                         | Refuses the module, as no output would look clean                                                 |     `1` |
| Libraries                    | `grep` fails                                                       | Finds no library outside `/usr/lib`, so this check passes. Issue 37 fixes it                      |     `0` |
| Load test                    | The test program doesn't compile, or the module doesn't load in it | Prints which                                                                                      |     `1` |
