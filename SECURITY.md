# 🔒 Security policy

## 📖 Table of contents

- [🎯 Supported versions](#-supported-versions)
- [📣 Reporting a vulnerability](#-reporting-a-vulnerability)
- [🧭 What's in scope](#-whats-in-scope)
- [🚧 Known limits](#-known-limits)

## 🎯 Supported versions

Only the latest release gets security fixes. As of 2026-12-26 that's v0.1.0,
which isn't ready for use yet, as the [README](README.md#-status) says.

## 📣 Reporting a vulnerability

**Please don't open a public issue for a security problem.** Report it privately
instead:

1. Go to the repo's
   [Security tab](https://github.com/jjloneman/pam-duo-macos-updater/security).
2. Choose **Report a vulnerability**.
3. Describe the problem, and include a proof of concept if you have one.

- **Who sees it:** only the maintainer.
- **What happens next:** you'll get a reply once it has been triaged. This is
  one person's project, so there's no promised response time.
- **Credit:** once a fix is released, the advisory is published and you're
  credited, unless you'd rather not be.
- **Leave out your own secrets:** never include your Duo keys or API hostname in
  a report.

## 🧭 What's in scope

This repo's code, docs and tooling are in scope. For the tool, these count:

- **Root:** any way to get the unedited script, or the installed helper, to run
  or install something else as root, other than the known limits below.
- **The root-owned helper:** a way around its refusals, its checksum check, or
  its comparison with the source copy.
- **Failing open:** anything that lets `sudo` succeed with no valid approval or
  password, or installs a config with `failmode` other than `secure`.
- **Rollback:** a case where a failed or denied proof leaves the new module in
  place and reports success.
- **Verification:** a build that passes the checks while carrying a
  user-writable path or library.
- **Download checks:** a way to get a tampered release past the checksum check.
- **Environment overrides:** an environment variable that changes a path or
  security setting in a real run.
- **Leaks:** a key, API hostname or alert topic reaching a log, an alert, or
  this repo.

These don't count:

- **Upstream bugs:** problems in `pam_duo`, OpenSSL, macOS or Duo's service.
  Please report them to those projects.
- **Dev dependencies:** a problem in a formatter or Changesets dependency that
  never runs in the tool. Please report it upstream.
- **Already root:** an attack that needs root to begin with.

## 🚧 Known limits

These are known and accepted for now, so they aren't new findings. A report
showing one is worse than described here is welcome. Each describes the plan for
the imported code, as of 2026-11-06.

- **The module is built as a normal user.**
  - A process already running as that user can tamper with the build, and an
    approval would then install what it produced.
  - The verify step and the root-owned helper limit this but can't remove it.
  - Only approve installs you started. Building under a separate unprivileged
    user would close it, and that's out of scope for the current plan.
- **Some other PAM modules could satisfy the second approval,** as of
  2027-01-01.
  - The second approval proves the new module works by running `sudo` with
    password fallback off. Another module that succeeds without typing could
    pass it, so a broken Duo module could be marked proven.
  - Touch ID is covered: an install refuses to start if `pam_tid` is set up for
    `sudo` and Apple's module wouldn't stay out of that approval. See
    [how it's told apart](docs/decisions/two-approvals.md#touch-id).
  - Others aren't checked for, such as `pam_u2f` for security keys or
    `pam_watchid` for an Apple Watch. This comes from PAM's order, and none was
    tried.
    [Issue 116](https://github.com/jjloneman/pam-duo-macos-updater/issues/116)
    covers them.
- **Modules are user-writable, and only the helper is root-owned.**
  - The main script and its `lib/*.zsh` modules can be edited by the user, or by
    anything running as that user.
  - The only commands the unedited script asks `sudo` to run are the separate,
    root-owned helper, which sources nothing, and macOS's own `install` and
    `touch`. An install refuses to start if the installed helper differs from
    the repo's copy, until a person reviews the diff and reinstalls it. See
    [why the helper is root-owned](docs/decisions/root-owned-helper.md).
  - An edited script could use an approval to run anything as root, because
    `sudo` doesn't tie an approval to one command. Only approve installs you
    started, from a copy you trust. See
    [what the first approval authorizes](docs/decisions/first-approval-scope.md),
    as of 2026-12-25.
  - The user-writable code still decides what's built, and can show misleading
    output or send false alerts.
- **A forced kill can skip rollback.** `SIGKILL` during the proof leaves the new
  module live and unproven, and so does losing power. A leftover marker then
  raises an alert, even after a restart, and the next install restores the
  proven module first, unless something else, such as the Duo config, is refused
  before that. See
  [issue 27](https://github.com/jjloneman/pam-duo-macos-updater/issues/27).
- **Other accounts on the Mac may be able to read the ntfy topic,** as of
  2026-12-27. The tool doesn't check its file's mode, and `ps` shows the topic
  while an alert is being sent. Whoever has it can read the alerts or send fake
  ones. See
  [who can read the tool's files and topic](docs/decisions/private-files.md) for
  the planned fix.
- **A loose umask opens the state folder,** as of 2026-12-27. Under a umask of
  002 the tool creates it with mode 775, so another account could write there
  and run a command as you. Close it with
  `chmod 700 ~/.local/state/pam-duo-macos-updater` and
  `chmod go-w ~/.local ~/.local/state`. The same record has the planned fix.
- **Unexpected pushes:** anything running as you can start `sudo`, which sends a
  push. Deny a push you didn't start, or didn't expect at that moment, whatever
  it shows: on macOS the command in it can be blank or false, as of 2026-12-25
  ([how that was checked](docs/decisions/first-approval-scope.md#evidence)).
- **Duo being down means passwords:** with `failmode = secure`, an outage falls
  back to the password prompt, never to open access. The setup keeps password
  fallback so an outage can't lock you out.
