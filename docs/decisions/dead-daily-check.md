---
type: Decision
title: "How a dead daily check gets noticed"
description:
  "Each good daily check will put off a warning held by ntfy, so the phone hears
  only when checks stop, and install will run a check at once."
tags:
  - alerts
  - daily-check
  - dead-mans-switch
  - heartbeat
  - launchd
  - monitoring
  - ntfy
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T07:42:04Z" }
verified: { by: "human:jjloneman", at: "2026-12-25T07:58:37Z" }
sources:
  - id: apple-launchd-guide
    resource: https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html
    title: Creating Launch Daemons and Agents
  - id: launchctl-manual
    resource: man:launchctl
    title: launchctl manual, macOS 27.3.1
  - id: launchd-plist-manual
    resource: man:launchd.plist
    title: launchd.plist manual, macOS 27.3.1
  - id: ntfy-publish
    resource: https://docs.ntfy.sh/publish/
    title: ntfy - publishing, scheduled delivery and limits
---

# How a dead daily check gets noticed

The daily check is what sends alerts, so when it stops, the phone goes quiet.
That looks the same as "nothing to report".

## Decision

The owner chose both parts on 2026-12-25. Neither is built yet.

### A check that stops

- **The phone gets a warning only if the check stops.** Each good scheduled
  check will leave a message with ntfy, to be delivered 3 days later, and
  replace the one from the day before. While checks work, it never arrives.
- **[Issue 79](https://github.com/jjloneman/pam-duo-macos-updater/issues/79)
  adds it.** Until then, a stopped check shows only when someone runs the tool's
  `auto` or `status` command, and the README says so.
- **A separate monitoring service stays an optional extra,** in
  [issue 58](https://github.com/jjloneman/pam-duo-macos-updater/issues/58).

Options that lost, with claims about macOS sourced from its manuals on
2026-12-25 and the rest inferred that day:

- **Rejected: only document the gap.** A Mac left at the login screen could miss
  a security release for as long as nobody runs either command.
- **Rejected: a weekly "the check is alive" message.** Someone has to notice a
  message that didn't come, and 52 a year need nothing done.
- **Rejected: a system job that runs with nobody logged in.** It could run as
  the user, not root [launchd-plist-manual]. But setting it up takes root and a
  root-owned file, and it says nothing when the job is broken, the Mac is off or
  the network is down.
- **Rejected: `cron`.** It says nothing when it's broken either, and it skips
  jobs while the Mac sleeps [launchd-plist-manual].
- **Rejected as the only answer: a separate monitoring service.** It also
  notices a broken ntfy and can wait longer, but it protects only people who set
  up another account.

### A job that has never worked

- **`install` will run a check at once** and say whether it worked, while
  someone is at the Mac to fix it.
- **`auto` and `status` will warn until a check has succeeded since the last
  install,** with no quiet days first.
- **[Issue 80](https://github.com/jjloneman/pam-duo-macos-updater/issues/80)
  adds both.**

Options that lost (Inferred 2026-12-25):

- **Rejected: remember the first install's date.** Reinstalling could no longer
  restart the clock, but a broken job would still go unnoticed for up to 3 days,
  and it adds a state file that can be missing, empty or garbage.
- **Rejected: run a check at every login,** with `RunAtLoad`. It can start
  before the network is up and send a false failure, and `install` still
  wouldn't say whether it worked.

## Why

- **The check only runs while its user is logged in.** It's a per-user launchd
  agent, and those run only during a login and are stopped at logout (Sourced
  2026-12-25) [apple-launchd-guide].
- **A job that never runs can't alert about itself.** `auto` and `status` warn
  when the job isn't loaded, or after 3 days without a success, but only when
  someone runs them (Inferred 2026-12-25, from the code). A related case,
  [a dead runtime](why-zsh.md), was silent too.
- **Reinstalling hides a job that has never worked.** Its age is read from the
  plist's modification time. With a plist 4 days old, the check behind both
  commands warned; after `install` ran again, it didn't (Tested 2026-12-25, with
  a stand-in for `launchctl`).
- **ntfy can hold the warning.** Its docs describe this use and call it a dead
  man's switch (Sourced 2026-12-25) [ntfy-publish]. On an unused topic, a second
  scheduled message with the same ID replaced the first, which never arrived,
  and the second arrived on time (Tested 2026-12-25).
- **launchd can start a job at once,** whatever its schedule, with
  `launchctl kickstart` (Sourced 2026-12-25) [launchctl-manual].

## Consequences

- **A Mac that's asleep or off for 3 days sets the warning off.** ntfy.sh
  accepted a delay of 3 days and refused 4 (Tested 2026-12-25), so a laptop
  closed from Friday's check until after Monday's would do it (Inferred
  2026-12-25).
- **It's sent once,** with no repeat, unlike the tool's other alerts (Inferred
  2026-12-25).
- **It can't tell that ntfy is broken,** since it takes the same path as every
  other alert (Inferred 2026-12-25).
- **It shares ntfy.sh's limit** of 250 messages a day per network address
  (Sourced 2026-12-25) [ntfy-publish]. Once other senders on the network use
  those up, ntfy.sh refuses every message until the limit resets (Tested
  2026-12-25), so alerts and the daily refresh would fail too (Inferred
  2026-12-25).
- **Anyone who knows the topic can cancel it.** ntfy.sh took a cancel request
  with no credentials (Tested 2026-12-25). That's accepted. Closing it takes a
  topic that refuses writes without a token, using the access token in
  [issue 59](https://github.com/jjloneman/pam-duo-macos-updater/issues/59)
  (Inferred 2026-12-25).
- **An `install` with no network will fail,** and `auto` will report a problem
  until a check works. This follows from the design.

## Not verified

- **Whether a scheduled message survives a restart of ntfy's server.**
- **Neither part has run against a real launchd job.**
