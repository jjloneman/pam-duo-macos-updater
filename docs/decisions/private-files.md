---
type: Decision
title: "Who can read the tool's files and topic"
description:
  "New state and log folders will be private, a topic file others can open will
  bring a warning, and curl will read the topic itself, so it stays out of ps."
tags:
  - alerts
  - chmod
  - curl
  - ntfy
  - permissions
  - ps
  - secrets
  - umask
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-27T17:45:41Z" }
verified: { by: "human:jjloneman", at: "2026-12-27T18:23:45Z" }
sources:
  - id: curl-manual
    resource: https://curl.se/docs/manpage.html
    title: curl's manual page
  - id: ntfy-publish
    resource: https://docs.ntfy.sh/publish/
    title: ntfy - Publishing
  - id: xdg-base-directory
    resource: https://specifications.freedesktop.org/basedir/latest/
    title: XDG Base Directory Specification
---

# Who can read the tool's files and topic

The ntfy topic is the only thing that keeps other people from reading the tool's
alerts or sending fake ones. Today other accounts on the Mac may be able to see
it, and the tool doesn't say so. Its state and log folders normally hold no
secrets, but someone who can write to the state folder can misuse the script.

## Decision

The owner chose this on 2026-12-27.

- **The state and log folders will be created private,** with `umask 077` set
  only around `mkdir -p`, so any missing parent folder is private too.
- **A folder that already exists keeps its mode.** The tool will warn when group
  or other can write to it, and print the `chmod 700` that closes that folder.
- **An open topic file will bring a warning.** `status`, `auto` and `install`
  will warn when group or other has any access to it, and print the `chmod 600`.
  Alerts still go out.
- **The check reads modes through links,** with `stat -L`, and warns when `stat`
  fails.
- **curl will read the topic file itself,** with `--variable topic@<file>` and
  `--expand-url 'https://ntfy.sh/{{topic:trim:url}}'`, so the topic is never in
  its arguments. Both functions matter: with neither, the file's own line end
  makes curl refuse the address, and with `url` alone it becomes part of the
  topic. With `trim` alone, a space inside the topic makes curl refuse the
  address (Tested 2026-12-27).

[Issue 97](https://github.com/jjloneman/pam-duo-macos-updater/issues/97) adds
the folders and warnings, and
[issue 98](https://github.com/jjloneman/pam-duo-macos-updater/issues/98) changes
the curl call. Until then, the tool does none of this. What `status` and `auto`
return for a warning is left to
[issue 48](https://github.com/jjloneman/pam-duo-macos-updater/issues/48).

Options that lost, for the folders:

- **Rejected: leave them at the usual mode.** A umask of 002 would then be
  enough to let the Mac's other accounts change them, since ordinary accounts
  share the `staff` group (Inferred 2026-12-27).
- **Rejected: set 700 on every run.** It would silently undo a mode the owner
  chose. When the folder is a link, it changes the folder behind it (Tested
  2026-12-27).
- **Rejected: `mkdir -m 700`.** Missing parent folders keep the usual mode,
  which is 775 under a umask of 002 (Tested 2026-12-27). Others could then
  rename the private folder away and put their own in its place (Inferred
  2026-12-27).
- **Rejected: `umask 077` for the whole script.** It would also change the mode
  of everything the build makes, for no gain (Inferred 2026-12-27).

For the topic file:

- **Rejected: don't check it.** Nobody would learn that the one secret here is
  exposed.
- **Rejected: refuse to send alerts until it's fixed.** A permissions slip would
  silence the alerts that say something is wrong.
- **Rejected: fix the mode.** The tool doesn't make this file, which may be a
  link into a dotfiles folder.
- **Rejected: keep the topic in the Keychain.** The daily job would then depend
  on the Keychain being unlocked (Inferred 2026-12-27).

For the topic in curl's arguments:

- **Rejected: leave it there** unless the Mac has other users. A private topic
  file would still leak through `ps`.
- **Rejected: pass the URL on stdin with `--config -`.** It hides the topic too,
  but a topic file holding a quote and a new line can add settings to curl
  (Tested 2026-12-27).
- **Rejected: also ignore `~/.curlrc`, with `-q`.** A `verbose` line there does
  log the topic (Tested 2026-12-27). But that file can hold a proxy the alerts
  need.

## Why

Tests ran on macOS 27.3.1 with its curl 8.14.1, in a scratch home folder,
against a local server.

- **ntfy calls the topic "essentially a password"** (Sourced 2026-12-27)
  [ntfy-publish].
- **Both folders get mode 755 under the usual umask of 022, and 775 under 002**
  (Tested 2026-12-27).
- **Writing to the state folder can run a command as the owner,** through what
  an alert marker or timestamp holds, as
  [issue 31](https://github.com/jjloneman/pam-duo-macos-updater/issues/31) shows
  (Tested 2026-11-16).
- **The XDG spec says to create a missing folder with mode 0700,** and not to
  change the permissions of one that exists (Sourced 2026-12-27)
  [xdg-base-directory]. It covers the state folder. The log folder is in macOS's
  own `~/Library/Logs`, and will follow the same rule.
- **A topic file is easily left readable.** Writing it with `print` gives it
  mode 644, and git doesn't record that a file was 600 (Tested 2026-12-27).
- **`ps` shows the topic for as long as curl runs,** retries included, and it
  shows one account's arguments to another (Tested 2026-12-27).
- **curl's own error can log the topic.** When it holds `[` or `{`, curl prints
  the whole URL (Tested 2026-12-27). ntfy allows only letters, digits, `_` and
  `-` in a topic (Sourced 2026-12-27) [ntfy-publish], so only a mistyped one
  leaks this way.
- **Letting curl read the file closes both.** The topic wasn't in `ps`, line
  ends and spaces around it were dropped, and odd characters were escaped
  (Tested 2026-12-27).

## Consequences

- **An existing install stays readable** until its owner runs the `chmod`, and
  gets a warning only if others can write there.
- **An existing folder's parents aren't checked.** Under a parent others can
  write to, they could still swap a private folder for their own (Inferred
  2026-12-27). The README gives a `chmod go-w` for the state folder's parents.
- **The warning can be a false alarm.** A 644 topic file inside a private folder
  is out of others' reach, but still warns.
- **An access list can hide a problem.** A 600 file that an ACL opens to
  everyone still reads as 600 (Tested 2026-12-27).
- **Alerts will need curl 8.3.0 or later,** which added `--variable` (Sourced
  2026-12-27) [curl-manual].
- **An empty topic file still sends,** to ntfy's bare address (Tested
  2026-12-27), so issue 31's check is still needed.
- **Later calls have to hide the topic too:** the scheduled warning in
  [issue 79](https://github.com/jjloneman/pam-duo-macos-updater/issues/79) and
  the access token in
  [issue 59](https://github.com/jjloneman/pam-duo-macos-updater/issues/59).

## Not verified

- **Which macOS versions ship a curl older than 8.3.0,** and how the alert fails
  there.
- **The owner's real folders and topic file weren't read,** so whether they
  would bring a warning isn't known.
- **No second account was used.** What one could read or change is inferred from
  the modes, and from `ps` showing other users' processes.
