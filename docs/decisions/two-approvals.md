---
type: Decision
title: "Why the install takes two approvals"
description:
  "One approval starts the root helper and a second proves the new module
  approves sudo, with the old module restored if the proof doesn't pass."
tags:
  - duo
  - failmode
  - pam
  - proof
  - rollback
  - sudo
  - touch-id
  - unattended
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T13:20:21Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-25T07:58:37Z" }
  - { by: "human:jjloneman", at: "2026-12-27T18:23:39Z" }
  - { by: "human:jjloneman", at: "2027-01-01T09:04:12Z" }
  - { by: "human:jjloneman", at: "2027-01-02T11:35:24Z" }
  - { by: "human:jjloneman", at: "2027-01-02T15:29:41Z" }
sources:
  - id: apple-pam-modules
    resource: https://github.com/apple-oss-distributions/pam_modules/tree/pam_modules-217.0.1
    title: Apple's pam_modules 217.0.1 source
  - id: apple-sudo
    resource: https://github.com/apple-oss-distributions/sudo/tree/sudo-114.0.2
    title: Apple's sudo 114.0.2 source
  - id: duo-unix-docs
    resource: https://duo.com/docs/duounix
    title: Duo Unix - two-factor authentication with PAM
---

# Why the install takes two approvals

A new module can only be judged by whether it really approves `sudo`, and if it
can't, nobody should be left without `sudo`.

## Decision

The code works this way.
[Issue 2](https://github.com/jjloneman/pam-duo-macos-updater/issues/2) brought
it in, and
[issue 3](https://github.com/jjloneman/pam-duo-macos-updater/issues/3) split it
into modules.

1. **Build and verify** as the normal user, with no approval.
2. **First approval:** starts the root-owned helper, which refuses an unsafe
   setup, checks a root-only copy of the module against its checksum, keeps the
   old module as `pam_duo.so.previous`, and swaps atomically.
3. **Second approval:** with the helper still running, the script forgets cached
   approvals with `sudo -k`, then runs
   `SUDO_ASKPASS=/usr/bin/false sudo -A touch <flag>`, so a password can't stand
   in for Duo. Nothing can be typed, so
   [Duo's `autopush` must be on](autopush.md).
4. **The result:**
   - The helper sees the flag and exits 0. Markers hold this run's ID, so a
     leftover can't pass as this run.
   - No approval within 3 minutes, or a closed terminal: it restores the old
     module.

Helper exit codes:

| Code | Meaning                    |
| ---: | :------------------------- |
|    0 | Proven                     |
|    2 | Refused, and not installed |
|    3 | Restored after no approval |
|    4 | Restored after a signal    |
|    5 | The restore itself failed  |

- **It never runs unattended:** an install needs a terminal and a person each
  time.
- **It doesn't start if Touch ID could give the second approval,** as
  [below](#touch-id).
- **Password fallback stays:** the PAM line is `sufficient`, and `failmode` must
  be `secure`.

## Why

- **The second approval tests what stubs can't.** Only a real push through the
  new module shows it works with real `sudo` and real Duo.
- **Unattended installs are too risky:** a root job compiling downloads and
  replacing what `sudo` loads could break `sudo` with nobody watching.
- **Ordering bugs have happened.** Each of these came from building or testing
  the earlier script:
  - `sudo` caches approvals for about 5 minutes per terminal, so a proof could
    send no push. Hence `sudo -k`.
  - A leftover flag looked like this run's swap. Hence the run ID.
  - A swap marker written before the rename could've let the proof run against
    the old module. Hence announcing after acting.
- **`failmode` must be replaced, not assumed:** Duo's default is `safe`, which
  allows access on a service or configuration error [duo-unix-docs].

Evidence, from the earlier script, on one Mac with duo_unix 2.3.0 and OpenSSL
3.5.9, on 2026-11-06:

- **Approved install:** the log recorded `proven after 16s`.
- **Denied install:**
  - Exactly two pushes arrived, so `sudo -k` does force a new approval.
  - `sudo -A` printed `no password was provided`, then `a password is required`,
    and sent no further push. That depends on
    [Duo's `prompts` setting](autopush.md#consequences), which can repeat a
    denied push.
  - The old module was back about 3 minutes after the swap, by checksum, and no
    markers remained.

### Touch ID

`sudo` takes the first `sufficient` module that succeeds. With Duo's module
broken, a fingerprint would pass the proof, whichever of the two is listed first
(Inferred 2027-01-01, from PAM's order).

- **From macOS 26, Apple's module stays out by itself.** `pam_tid` declines
  without asking when `sudo` runs with `-A`, as the proof does
  [apple-pam-modules] [apple-sudo]. Neither half is in the sources for macOS
  15.6 (Sourced 2027-01-01).
- **An install refuses to start where it wouldn't.** That's when `pam_tid` is in
  use in `/etc/pam.d/sudo`, `/etc/pam.d/sudo_local` or a config they include,
  and its file doesn't hold the name of that setting, `askpass-enabled`. Of
  those, one it can't read refuses too. It looks before building, and again
  before the first approval, as a build takes long enough for the config to
  change. macOS 27.3.1's module holds the name (Tested 2027-01-01).
  - **Two rare kinds of include are missed:** one whose line is split or quoted,
    and one PAM finds outside `/etc/pam.d` (Tested 2027-01-01, with stand-in
    files).
    [Issue 116](https://github.com/jjloneman/pam-duo-macos-updater/issues/116)
    covers them.
- **Rejected: refuse whenever Touch ID is listed.** It would be simpler, but it
  would stop installs where Apple's module already stays out, and
  [Touch ID stays first](why-duo.md#decision) on the Mac tested.
- **Rejected: check the macOS version.** It says less than looking for the
  behavior itself.
- **Rejected: count the enrolled fingerprints.** The count can change before the
  proof runs.
- **Rejected: check in the helper.** The script can refuse before it builds
  anything, and the helper has no room left under its line limit.

### A restart during the proof

If the Mac stops while the helper waits, nothing restores the old module, so
what's left on disk has to say the live one was never proven.
[Issue 24](https://github.com/jjloneman/pam-duo-macos-updater/issues/24) found
that it didn't.

- **The marker is kept beside the module,** as
  `/usr/local/lib/pam/pam_duo.so.swapped`. It used to be in `/var/run`, which
  macOS empties as it starts. An unproven module then stayed live with no alert,
  and the next install kept it as the backup (Tested 2026-12-27).
  - Now the next install restores the proven module first (Tested 2027-01-02, in
    a sandbox: an install was killed during its proof, everything the helper
    keeps in `/var/run` was removed in place of a restart, and another install
    ran).
  - On the Mac tested, only root can write in that folder, and the script can
    still read the marker (Tested 2027-01-02). The helper doesn't check the
    folder, but anyone who could write there could replace the module itself.
  - The proof's own flag and the lock stay in `/var/run`, as losing them in a
    restart is right.
- **Everything is flushed to disk in order, with `sync`:** the backup before the
  marker exists, then the marker before the swap, and a restore before the next
  install changes the backup. So a power loss is unlikely to leave an unproven
  module with no marker, or a marker beside a half-written backup (Inferred
  2027-01-02, from the order, which tests check). [Not verified](#not-verified)
  says why it's only unlikely.
  - Two smaller gaps are left to
    [issue 43](https://github.com/jjloneman/pam-duo-macos-updater/issues/43):
    losing power in the moment between a restore and its flush, or just after a
    proof, whose marker could then come back.
- **Rejected: flush only the files that matter.** macOS's `dd` command can do
  that for one file with `conv=fsync` (Sourced 2027-01-02, from its manual). It
  wouldn't wait for other disks, so a stuck one couldn't stall an install. But
  it takes a call for each file, and its manual promises nothing about the
  folder entry that makes a new file findable. One `sync` covers both.
- **Rejected: have the helper also look in `/var/run`.** It would notice an
  install that the version before this one left unfinished. That can only matter
  until the next restart, which empties that folder, and the helper has no room
  left under its line limit.

## Consequences

- **Two pushes per install,** roughly 10 installs a year based on past OpenSSL
  and duo_unix releases.
- **The live module and the backup match after a rollback,** because the install
  overwrites the backup with the live module before swapping.
- **Leftover state is handled first:** if an earlier install left its marker,
  the proven module is restored before the new one is staged, so an unproven one
  can't become the backup.
  - **Nothing that reads the disk may refuse before that restore.** Otherwise an
    unrelated problem, such as a bad Duo config, keeps an unproven module live.
    The helper used to check the config first, and did that (Tested 2026-12-28).
    Now only its arguments, root and the lock come first (Tested 2027-01-02, in
    a sandbox).
    [Issue 27](https://github.com/jjloneman/pam-duo-macos-updater/issues/27) has
    the details.
  - **A restart doesn't change that,** as
    [the marker outlasts one](#a-restart-during-the-proof).
- **A forced kill or a power loss can skip the restore.** A leftover marker then
  raises an alert, after a restart too.
- **A repair by hand has to remove the marker,** as a restart no longer does.
  Until it's gone the alerts go on, and the next install puts the backup over
  the repaired module, even if it's then refused.
- **Before macOS 26, Touch ID for `sudo` has to be commented out for an
  install,** and can go back once it's done.
- **Other modules that need no typing are a known gap,** such as `pam_u2f` or
  `pam_watchid`. They could pass the proof in the same way, and nothing looks
  for them.
  [Issue 116](https://github.com/jjloneman/pam-duo-macos-updater/issues/116)
  covers them.

## Not verified

- No Mac has been restarted or lost power during a proof. macOS says `sync` may
  return before everything is written (`man 2 sync`), so the flushes make a loss
  in the wrong moment unlikely, not impossible. A real restart is left to
  issue 7.
- A closed terminal during the proof hasn't had a real run. It's on the
  real-test list in issue 7.
- No fingerprint has been offered to a proof, on any macOS. That `sudo -A` is
  what turns on `askpass-enabled` is read from Apple's sources, and only
  `pam_tid`'s half was checked on the Mac tested, as its `sudo` can't be read
  without root. It's left to issue 7's real tests.
- Whether a job with no terminal can trigger a push is unproven.
- No real install has run from this repo's code as of 2027-01-01. Its tests use
  stand-ins for `sudo` and Duo.
