---
type: Decision
title: "Why the daily check waits for an update"
description:
  "The daily check waits up to an hour for a running update to end, so it never
  alerts about a state that's about to change."
tags:
  - alerts
  - concurrency
  - daily-check
  - false-alarm
  - flock
  - lock
  - race-condition
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T11:52:00Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-27T18:23:55Z" }
  - { by: "human:jjloneman", at: "2027-01-01T09:04:12Z" }
  - { by: "human:jjloneman", at: "2027-01-02T12:35:34Z" }
sources:
  - id: sudoers-manual
    resource: man:sudoers
    title: sudoers manual, macOS 27.3.1
  - id: zsh-modules-manual
    resource: man:zshmodules
    title: zshmodules manual, zsh 5.9
---

# Why the daily check waits for an update

The daily check runs at 10:00, which can be in the middle of an update. Before
it waited for the update to end, it then sent alerts that weren't true.

## Decision

The owner chose this on 2026-12-27, and
[issue 5](https://github.com/jjloneman/pam-duo-macos-updater/issues/5) built it.

- **The check waits its turn.** It takes the lock that `auto`, `build` and
  `rebuild` take for an update, waits up to 1 hour for it, then runs as usual.
- **An update waits for a check too,** for up to 5 minutes. After that it's
  refused, with nothing changed.

Options that lost (Inferred 2026-12-27, except where the table below tests it):

- **Rejected: fail when the lock is held.** A normal update at 10:00 would send
  "Daily check failed".
- **Rejected: skip that day's check.** Everything it would have reported waits a
  day, including an install that couldn't restore the old module.
- **Rejected: run, but hold back the "update ready" and "install didn't finish"
  alerts.** Neither side would ever wait. But a failed restore would reach the
  phone a day late, and it needs a second lock for overlapping checks, a second
  look at the installed version, and a rule for each alert about an install.
- **Rejected: leave it as it is.** Being told to test `sudo` during a healthy
  install is a false alarm about the most serious problem there is.

## Why

Each case ran on 2026-12-27 in a sandbox, using the script's own check and alert
code, with stand-ins for the release lookup, the alert's send and the update.
"Holding back" is the third rejected option, and "No lock" is how it was before.

| Case                                    | No lock       | Holding back      | Waiting            |
| :-------------------------------------- | :------------ | :---------------- | :----------------- |
| Two checks overlap                      | 2 same alerts | Not tested        | 1 alert            |
| An update ends while the check sends    | False alert   | No alert          | No alert           |
| The check runs during a healthy install | False alert   | No alert          | No alert           |
| A slow lookup outlasts the update       | False alert   | No alert          | No alert           |
| An install can't restore the old module | Alert         | No alert that day | Alert once it ends |

- **Every alert describes how things stand after the update,** because the check
  reads nothing until it has the lock (Tested 2026-12-27).
- **One lock covers every case,** including two checks at once (Tested
  2026-12-27).
- **A crash can't leave the lock behind.** With its holder killed, the lock was
  free at once, though a child process was still running (Tested 2026-12-27).

## How it works

- **The check takes the lock before it reads anything,** the marker of an
  unfinished install included, and holds it until it ends.
- **After an hour it fails with an alert** saying that another run still holds
  the lock. A healthy update should hold it for about 5 minutes: a 56-second
  build ([Why zsh](why-zsh.md)), two pushes, and a proof of up to 3 minutes
  (Inferred 2026-12-27).
- **A wait for the network will come before the lock,** so it doesn't hold up an
  update.
  [Issue 34](https://github.com/jjloneman/pam-duo-macos-updater/issues/34) adds
  that wait.
- **Once `auto`, `build` or `rebuild` has the lock, it reads what's installed
  again** and chooses what to build again. It may have waited for another
  update, so it stops if there's nothing left to do, unless `--reinstall` was
  given.
  - It doesn't look up the releases again, as it has waited only minutes.
  - If the other update's install never finished, it fails and says to test
    `sudo`, rather than say all is well.
- **Whatever waits says so,** in the log or the terminal.
- **Both limits are named constants** that a test can shorten.
- **The script never opens the lock file again while holding it,** to read or to
  write, and never takes the lock inside `$( )`. Each releases it early (Tested
  2026-12-27) [zsh-modules-manual].

## Consequences

- **An update can pause for a check.** A check normally takes about 2 seconds
  ([Why zsh](why-zsh.md)), but could take minutes on a bad network (Inferred
  2026-12-27).
- **An update left at a password prompt sets off the alert.** `sudo`'s prompt
  has no time limit unless one is set (Sourced 2026-12-27) [sudoers-manual], so
  the check gives up after an hour and says it failed. Its other alerts wait for
  the next check.
- **The hour is clock time.** A waiting process that was paused past its limit
  gave up as soon as it resumed (Tested 2026-12-27), so a Mac put to sleep in
  the middle of an update may do the same (Inferred 2026-12-27).
- **A check that waited counts as a good one** once it succeeds, so it renews
  the warning in [How a dead daily check gets noticed](dead-daily-check.md). One
  that gave up doesn't.
- **An `install` run during an update may report a failure,** once
  [issue 80](https://github.com/jjloneman/pam-duo-macos-updater/issues/80) has
  it run a check and wait a limited time (Inferred 2026-12-27).
- **A signal trap must exit.** One that only cleans up would leave the check
  waiting (Tested 2026-12-27).
  [Issue 46](https://github.com/jjloneman/pam-duo-macos-updater/issues/46)
  decides whether the script traps signals.

## What it doesn't cover

- **A script that's killed while its helper carries on.** That frees the lock,
  so a check, `auto` or `status` can say the install didn't finish while the
  helper is still working (Inferred 2026-12-27, and 2027-01-02 for the last
  two).
- **Another account's update.** The lock is in the user's home folder, while the
  module is shared by the whole Mac (Inferred 2026-12-27). So another account's
  install that's still running looks like one that never finished (Inferred
  2027-01-02).
- **A real update or launchd job.** Neither was part of the tests, the ones in
  `test/` included (2027-01-01).

## Links

- [Issue 44](https://github.com/jjloneman/pam-duo-macos-updater/issues/44) asked
  for this decision.
