---
type: Decision
title: "What auto and status return for standing problems"
description:
  "Both commands print every problem that needs a person and return 1, using one
  list, while a release that is ready or held never counts."
tags:
  - alerts
  - auto
  - daily-check
  - exit-codes
  - monitoring
  - openssl
  - standing-problems
  - status
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T13:47:46Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-27T18:23:39Z" }
  - { by: "human:jjloneman", at: "2027-01-02T11:35:24Z" }
  - { by: "human:jjloneman", at: "2027-01-02T12:35:34Z" }
  - { by: "human:jjloneman", at: "2027-01-02T15:29:41Z" }
---

# What auto and status return for standing problems

`auto` is the command `update` runs, and `status` is the one a person or a
script runs to see how things are. Both used to end with `0` while something was
wrong. [Exit codes](../references/exit-codes.md) lists what each returns now.

## Decision

The owner chose the first four parts on 2026-12-27, and approved the rules after
them the same day.
[Issue 33](https://github.com/jjloneman/pam-duo-macos-updater/issues/33) built
it, in `lib/standing_problems.zsh`.

A **standing problem** is something that stays wrong, or soon will be, until a
person acts.

Claims under each "Options that lost" are inferred from the code on 2026-12-27
unless marked otherwise.

### What `auto` does

- **It prints each standing problem and returns `1`,** and still installs an
  update that's ready.
- **It returns `1` even when that install fixes the problem,** since it warned
  during that run. The next run is clean.

Options that lost:

- **Rejected: print them and return `0`.** The warning scrolls away in a long
  `update`, and nothing at the end brings anyone back to it.
- **Rejected: leave them to the phone alerts.** A missed alert, or one that
  couldn't be sent, leaves "up to date" on the screen.

### What `status` returns

- **It returns `1` when anything needs a person:** a standing problem, or
  something it couldn't read.

Options that lost:

- **Rejected: `1` only when it couldn't read something.** An unfinished install
  would then count as success, and it failed before this (Tested 2026-12-27).
- **Rejected: a separate number for a standing problem.** Either way a person
  reads the output, and
  [issue 60](https://github.com/jjloneman/pam-duo-macos-updater/issues/60) plans
  `status --json` for scripts that need more.

### When OpenSSL's series counts

- **It counts from 30 days before its support ends,** which is 2030-03-09 for
  3.5. The weekly alert and the printed warning still start 180 days before.

Options that lost:

- **Rejected: all 180 days.** Half a year of failures over something that isn't
  wrong yet teaches people to ignore them.
- **Rejected: only once support has ended.** `sudo`'s OpenSSL is by then already
  without fixes.

The 30 days is a judgment, not a measured value.

### When a missing module counts

- **It counts when the daily job was set up on that Mac, or an install never
  finished.** Set up means the job's plist exists, whether or not launchd has it
  loaded.
- **Otherwise both commands stay quiet about it and return `0`,** since `update`
  may run on Macs that don't use Duo.

Options that lost:

- **Rejected: never, as before.** The daily check alerts that Duo can't be
  approving `sudo`, while `update` said nothing (Tested 2026-12-27).
- **Rejected: when `sudo`'s PAM settings still name the module.** With both
  removed, `update` would go quiet while the daily check still alerts.

### Rules for both commands

- **They use one list of standing problems,** so they can't disagree about one:
  - the daily job isn't loaded, or hasn't succeeded lately;
  - the last daily run failed, and no check has succeeded since;
  - an install never finished;
  - the helper is missing, unsafe or different;
  - an installed release is no longer listed;
  - OpenSSL's series and a missing module, as above.
- **A new kind of alert counts too,** unless it's about a release that's ready
  or held. Those planned as of 2026-12-27 include:
  - an unusable ntfy topic, in
    [issue 31](https://github.com/jjloneman/pam-duo-macos-updater/issues/31);
  - an installed module that has changed or won't load, in
    [issue 53](https://github.com/jjloneman/pam-duo-macos-updater/issues/53);
  - a release date or checksum that can't be read, in
    [issue 78](https://github.com/jjloneman/pam-duo-macos-updater/issues/78);
  - no success since the last install, in
    [issue 80](https://github.com/jjloneman/pam-duo-macos-updater/issues/80);
  - a download nothing confirms, in
    [issue 85](https://github.com/jjloneman/pam-duo-macos-updater/issues/85).
- **A release that's ready or held never counts.** Installing it is what the
  tool is for. `auto` still returns `1` when it can't install a ready one, since
  that's its own work failing.
- **They look at the problem itself, not at its alert's marker file.**
- **What the Mac can answer alone is reported before the release lookup,** so
  being offline hides none of it.
- **An install that's still running isn't an unfinished one.** The helper's
  marker exists during both, so the lock tells them apart (Tested 2027-01-02,
  with a second process holding it). While another run holds the lock, both
  commands say it's too soon to tell.
- **Problems go to stderr and facts to stdout.**

### How a failed daily check is noticed

Claims here are Tested 2027-01-02 in a sandbox, unless marked otherwise.

- **A check that fails leaves a file in the state folder,**
  `last-check-failure`, and one that succeeds removes it. While it's there, both
  commands fail. It records the problem, not the alert, so it's there even when
  no alert could be sent.
- **launchd's own record covers a run that died before the script could write
  that file.** Any exit code but `0` counts, and so does a signal.
- **A check run by hand clears launchd's record** only when its success is later
  than the last line in `check.log`, which only launchd's runs write to. If the
  two are in the same second, or either time is missing, the failure stands.
- **While a check is running, launchd's record isn't judged,** since it's still
  about the run before.

## Why

- **`update` is the one time a person is surely reading,** so `auto` is the
  backstop for an alert that was missed or never sent (Inferred 2026-12-27).
- **`auto` already returns `1` for a dead daily job** (Tested 2026-12-27), so
  this extends what it does.
- **A marker is a poor sign of a problem** (Tested 2026-12-27):
  - It outlives a fix. With the helper fixed after a check, `status` still
    printed its alert as standing.
  - It can be missing. A check that failed while offline left none, because the
    alert couldn't be sent either.
- **launchd's last exit code isn't enough alone.** It describes launchd's own
  runs, so a good check run by hand wouldn't clear it (Inferred 2026-12-27).
  When the last success was recorded has to be weighed too.
- **A job that dies before the script starts sends no alert,** so `auto` would
  otherwise stay quiet for up to 3 days (Inferred 2026-12-27, from the code).
- **A number isn't enough to read that exit code.** launchd printed
  `78: EX_CONFIG` for one job on this Mac, and for one that a signal ended, no
  exit code at all, but `last terminating signal = Killed: 9` (Tested
  2027-01-02).

## Consequences

- **One bad moment during the daily check, such as no network, makes `auto` fail
  until a check succeeds.** Running `check` by hand clears it. This follows from
  the design.
- **Some problems can't be cleared at once,** and `update` reports its Duo step
  as failed until they are (Inferred 2026-12-27, from the code):
  - A pulled release clears only when a newer one is installed, which may still
    be in its 7-day wait.
  - An unfinished install clears only through another install, though one the
    helper then refuses is enough.
    [Issue 43](https://github.com/jjloneman/pam-duo-macos-updater/issues/43) may
    add a quicker way.
- **Restarting the Mac neither fixes nor hides an unfinished install.** The
  marker [outlasts a restart](two-approvals.md#a-restart-during-the-proof), so
  both commands keep reporting it.
- **A first setup fails `auto` for a while,** between setting up the daily job
  and adding the module. So does removing the module but not the job. This
  follows from the design too.
- **A check that starts while either command tests the lock may wait about a
  second,** and only when an install's marker is there (Inferred 2027-01-02,
  from the code).

## Not verified

- **Whether a restart, a logout or reinstalling the job clears launchd's
  record.** It's assumed to, which is why a failed check leaves its own file.
- **A run that dies without a word after a good check by hand.** launchd's log
  then shows nothing newer than that check, so it's missed until the last
  success is 3 days old (Inferred 2027-01-02, from the code).
- **A real launchd job's failure.** The tests use a stand-in that prints the
  lines above.
