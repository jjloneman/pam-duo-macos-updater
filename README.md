# 🔐 pam-duo-macos-updater

<!-- jj-kit-badges:start -->

[![CI](https://img.shields.io/github/actions/workflow/status/jjloneman/pam-duo-macos-updater/ci.yml?branch=main&label=CI&logo=githubactions&logoColor=white)](https://github.com/jjloneman/pam-duo-macos-updater/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/github/license/jjloneman/pam-duo-macos-updater?logo=opensourceinitiative&logoColor=white)](LICENSE)
[![OpenSSF Scorecard](https://img.shields.io/ossf-scorecard/github.com/jjloneman/pam-duo-macos-updater?label=OpenSSF%20Scorecard)](https://scorecard.dev/viewer/?uri=github.com/jjloneman/pam-duo-macos-updater)
[![Latest GitHub release](https://img.shields.io/github/v/release/jjloneman/pam-duo-macos-updater?logo=github&logoColor=white)](https://github.com/jjloneman/pam-duo-macos-updater/releases)
[![pnpm version pam-duo-macos-updater uses](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fjjloneman%2Fpam-duo-macos-updater%2Fmain%2Fpackage.json&search=%22packageManager%22%3A%20%22pnpm%40%28%5B0-9%5D%2B%5C.%5B0-9%5D%2B%5C.%5B0-9%5D%2B%29&replace=%241&label=pnpm&color=F69220&logo=pnpm&logoColor=white)](https://pnpm.io/)
[![Prettier version pam-duo-macos-updater uses](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fjjloneman%2Fpam-duo-macos-updater%2Fmain%2Fpackage.json&search=%22prettier%22%3A%20%22%28%5B0-9%5D%2B%5C.%5B0-9%5D%2B%5C.%5B0-9%5D%2B%29%22&replace=%241&label=Prettier&color=F7B93E&logo=prettier&logoColor=white)](https://prettier.io/)
[![CodeQL status](https://img.shields.io/github/actions/workflow/status/jjloneman/pam-duo-macos-updater/github-code-scanning%2Fcodeql?branch=main&label=CodeQL&logo=github&logoColor=white)](https://github.com/jjloneman/pam-duo-macos-updater/actions/workflows/github-code-scanning/codeql)
[![OKF version of pam-duo-macos-updater's records](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fjjloneman%2Fpam-duo-macos-updater%2Fmain%2Fdocs%2Fdecisions%2Findex.md&search=okf_version%3A%20%22%28.%2A%29%22&replace=v%241&label=%F0%9F%93%9A%20OKF)](https://github.com/jjloneman/pam-duo-macos-updater/blob/main/docs/decisions/index.md)

<!-- jj-kit-badges:end -->

Keeps a self-built [Duo](https://duo.com/docs/duounix)
[PAM](https://en.wikipedia.org/wiki/Pluggable_authentication_module) module
(`pam_duo`) patched on macOS, with a two-approval proof and rollback. New to
these? See
[what PAM and Duo are, and why this exists](#-what-pam-and-duo-are-and-why-this-exists).

- **Unofficial:** this project is not affiliated with Duo or Cisco.
- **Not ready for use yet:** as of 2026-11-10 the code is imported, unchanged in
  behavior, but hasn't been run for real from this repo. Don't install it.
- **It changes who can become root:** the tool replaces a module that `sudo`
  loads, so a mistake or a tampered build can break `sudo` or weaken it. Read
  [the limits and risks](#-limits-and-risks) first.

## 📖 Table of contents

- [🚨 Limits and risks](#-limits-and-risks)
- [💡 What PAM and Duo are, and why this exists](#-what-pam-and-duo-are-and-why-this-exists)
- [📦 Status](#-status)
- [🧭 What the tool does](#-what-the-tool-does)
- [🗂️ Where it keeps things](#️-where-it-keeps-things)
- [🧪 What has been tested](#-what-has-been-tested)
- [🧰 Development](#-development)
- [📚 Docs](#-docs)
- [🔒 Security](#-security)
- [🤝 Contributing](#-contributing)
- [📄 License](#-license)

## 🚨 Limits and risks

These describe the code imported in
[issue 2](https://github.com/jjloneman/pam-duo-macos-updater/issues/2), and the
setup it comes from.

- **macOS isn't a platform Duo lists.** As of 2026-11-06, Duo's Unix page names
  Linux, BSD, Solaris and AIX as tested, not macOS
  ([Duo Unix docs](https://duo.com/docs/duounix)). You'd be on your own, with no
  vendor support for this setup.
- **An approved push stands in for your password.** A denied push, or Duo being
  unreachable, falls through to the normal password prompt. That only holds with
  `failmode = secure`: Duo's default is `safe`, which allows access on a service
  or configuration error.
- **`failmode = secure` must come before most other settings.** Duo stops at the
  first config line it can't read, so a typo above that line can let `sudo`
  through with no push and no password. Only `ikey`, `skey` and `host` belong
  above it. An install is refused if a typo or any other setting is, or if any
  line is indented or 199 bytes or longer. See
  [why failmode must come before other settings](docs/decisions/failmode-position.md).
- **Installs need Duo's `autopush = yes`.** Nothing can be typed into the second
  approval, so without it no push arrives, and the old module is restored after
  3 minutes. Nothing checks for it yet. It applies to every `sudo`, and Duo
  recommends `prompts = 1` with it, so a denied push isn't sent again. See
  [why the proof needs autopush](docs/decisions/autopush.md).
- **The module is built as your normal user.** A process already running as you
  could feed in a malicious build, and an approval would then install it. Only
  approve installs you started. [SECURITY.md](SECURITY.md#-known-limits) has
  this and the other known limits.
- **Before macOS 26, an install won't start while Touch ID is set up for
  `sudo`.** A fingerprint could pass the second approval without using the new
  module. Comment out `pam_tid` in each file it names, usually
  `/etc/pam.d/sudo_local`, until the install is done. From macOS 26, Apple's
  module stays out of that approval by itself, so nothing needs changing. Other
  modules that need no typing, such as a security key's, aren't checked for. See
  [why the install takes two approvals](docs/decisions/two-approvals.md#touch-id).
- **Rollback isn't absolute.** A forced kill during the proof can skip the
  restore. The plan is to raise an alert from a leftover marker, not to promise
  recovery. Keep a root shell open while you're setting this up.
- **It runs on one Mac so far.** Its results come from one owner's machine, and
  it isn't built for anyone else's yet. Other macOS security settings, including
  System Integrity Protection, weren't tried, so results may differ. A setup
  guide and an undo guide are planned in
  [issue 6](https://github.com/jjloneman/pam-duo-macos-updater/issues/6), which
  is optional.
- **Silence doesn't mean the daily check is alive.** It only runs while you're
  logged in, and a stopped check can't alert you. The tool's `auto` and `status`
  commands warn when its job isn't loaded, when its last check failed, or after
  3 days without a successful one, but only when you run them. Reinstalling a
  job that has never worked restarts those 3 days. See
  [how a dead daily check gets noticed](docs/decisions/dead-daily-check.md) for
  the planned fix.
- **Nothing installs unattended, by design.** You need to be there, with your
  phone, for each install.

## 💡 What PAM and Duo are, and why this exists

- **PAM:**
  [Pluggable Authentication Modules](https://en.wikipedia.org/wiki/Pluggable_authentication_module)
  are the plug-ins macOS uses to decide whether a login or `sudo` is allowed. A
  file under `/etc/pam.d` lists which modules each service asks.
- **Duo:** [Duo](https://duo.com/product/multi-factor-authentication-mfa) is
  Cisco's two-factor authentication service, which sends an approval to your
  phone. [Duo Unix](https://duo.com/docs/duounix) includes `pam_duo`, the module
  that lets PAM ask Duo.
- **Together:** with `pam_duo` listed for `sudo`, you can approve `sudo` from
  your phone instead of typing your password.
- **Why not another authenticator:** code apps such as Google Authenticator mean
  typing a code, Microsoft Authenticator's push needs a work account, and Touch
  ID or a security key needs you at the Mac. See
  [why Duo](docs/decisions/why-duo.md).

A setup like this is hard to keep safe by hand, which is the gap this tool
fills:

- **You have to build the module yourself.** Duo doesn't list macOS, and
  [Homebrew's copy depends on files your user can write](docs/decisions/build-from-source.md),
  which `sudo` shouldn't load.
- **A self-built module doesn't update itself.** It carries its own OpenSSL, and
  nothing tells you when that or Duo Unix gets a security release.
- **A bad replacement can lock you out of `sudo`,** which is what you'd need to
  fix it. So each install has to
  [prove the new module works](docs/decisions/two-approvals.md), and put the old
  one back if it doesn't.

## 📦 Status

As of 2026-12-30:

- **In this repo:** the tool and its root helper, imported with a clean history,
  and tests written here since. Also the license, these docs, the formatter,
  lint and coverage tooling, CI, and [draft records](docs/decisions/index.md).
- **There are no install steps,** because it hasn't been run for real from this
  repo. This section will say when that changes.

The full plan, in seven steps, is in
[issue 1](https://github.com/jjloneman/pam-duo-macos-updater/issues/1).

## 🧭 What the tool does

This describes the imported code. It isn't ready for anyone to install yet.

- **Daily check:** reads the versions out of the installed module, compares them
  with published releases, and sends an alert when a release is ready, or when
  it finds a problem or fails. A check that doesn't run can't alert; see
  [how a dead daily check gets noticed](docs/decisions/dead-daily-check.md).
- **Waiting period:** a release must be 7 days old before it's used.
- **Build:** compiles OpenSSL and `pam_duo` from source, with a clean
  environment, so nothing `sudo` loads depends on files your user can write. See
  [why it builds from source](docs/decisions/build-from-source.md).
- **Verify:** rejects a build unless it links only `/usr/lib` libraries, has no
  user-writable paths built in, reports the expected versions, exports
  `pam_sm_authenticate`, and really loads.
- **Install, with two approvals:** one to start a root-owned helper that swaps
  the module, and one to prove the new module approves `sudo`. No proof within 3
  minutes restores the old module. See
  [why the install takes two approvals](docs/decisions/two-approvals.md) and
  [why the helper is root-owned](docs/decisions/root-owned-helper.md).

## 🗂️ Where it keeps things

| What                      | Where                                                             |
| :------------------------ | :---------------------------------------------------------------- |
| The script                | `bin/pam-duo-macos-updater`, which needs `lib/`: link, don't copy |
| The root-owned helper     | `/usr/local/libexec/pam-duo-macos-updater-root`                   |
| The module it updates     | `/usr/local/lib/pam/pam_duo.so`                                   |
| State and alert markers   | `~/.local/state/pam-duo-macos-updater/`                           |
| Logs                      | `~/Library/Logs/pam-duo-macos-updater/`                           |
| The ntfy topic, one line  | `~/.config/pam-duo-macos-updater/ntfy-topic`                      |
| The daily launchd job     | `io.github.jjloneman.pam-duo-macos-updater-check`                 |
| Unfinished-install marker | `/usr/local/lib/pam/pam_duo.so.swapped`                           |
| Proof marker and lock     | `/var/run/pam-duo-macos-updater-*`, `pam-duo-macos-updater.lock`  |

- **The topic is required:** without it, the daily check fails once it has
  something to send, but not before. Keep it out of anything public, since
  anyone with it can read the alerts or send fake ones.
- **Other accounts on the Mac may be able to read the topic.** Nothing checks
  its file's mode, so make it private with
  `chmod 600 ~/.config/pam-duo-macos-updater/ntfy-topic`. While an alert is
  being sent, `ps` shows the topic too, and a mistyped one can reach the log.
  See [who can read the tool's files and topic](docs/decisions/private-files.md)
  for the planned fix.
- **Keep the state folder closed to other accounts.** It's created with your
  usual mode, normally 755, which lets others look but not write. With a looser
  umask, such as 002, another account could write there and run a command as
  you. Close it with `chmod 700 ~/.local/state/pam-duo-macos-updater` and
  `chmod go-w ~/.local ~/.local/state`.
- **Exit codes** are in [the exit codes record](docs/references/exit-codes.md).

## 🧪 What has been tested

Real runs, with real root and real Duo, used the earlier script this repo
imported, not code from this repo. On 2026-11-06, on one Mac, with duo_unix
2.3.0 and OpenSSL 3.5.9:

- **Passed:**
  - An approved install.
  - A denied install, which sent exactly two pushes and restored the old module
    about 3 minutes after the swap.
  - Approving, denying and Duo being unreachable, for a plain `sudo`.
- **Not yet proven:**
  - A closed terminal during the proof, as a real run.
  - Ctrl-C or a restart during an install, as a real run.
  - An install straight after another approval, or with `sudo` set to keep none.
  - A real release going through the waiting period.
  - Anything in this repo's own layout, which is why the real tests are repeated
    in [issue 7](https://github.com/jjloneman/pam-duo-macos-updater/issues/7).

## 🧰 Development

You need Node 26 and pnpm for the repo's tooling, such as the formatter and
Changesets. The tool itself won't need either, and this isn't a Node project.

```sh
pnpm install
pnpm check
pnpm test
pnpm coverage
pnpm mutate
pnpm okf:verify
```

- **`pnpm install`** installs the repo's tooling, such as the formatter and
  Changesets, and turns on the git hooks.
- **`pnpm check`** checks that your zsh is a version this repo was tested on,
  formats, writes the badges at the top of this page, checks the size of
  `AGENTS.md`, lints, tests and checks the records in `docs/`.
- **`pnpm test`** runs the tests on their own.
- **`pnpm coverage`** runs the tests with a line tracer, and prints each file's
  coverage and missed lines.
- **`pnpm mutate`** breaks each of a short list of safety-critical lines in a
  scratch copy, one at a time, and fails unless a test notices.
- **`pnpm okf:verify`** is for the owner. It lists the records that need a
  sign-off, and commits the ones they pick as verified.

[CONTRIBUTING.md](CONTRIBUTING.md) covers the rest of the setup.

## 📚 Docs

Records are
[Open Knowledge Format](https://github.com/open-knowledge-format/open-knowledge-format/blob/527e81aff55992be21507e97004286789126f88c/SPEC.md)
v0.3 bundles, checked by [okf-tools](https://github.com/jjloneman/okf-tools).
Everything is an agent-written draft until its owner signs it off, from a
terminal, a pull request or the OKF dashboard issue.

- [docs/decisions/](docs/decisions/index.md): why it's built the way it is.
- [docs/references/](docs/references/index.md): facts, including the
  [exit codes](docs/references/exit-codes.md) and the
  [zsh scripting rules](docs/references/zsh-scripting-rules.md).
- [docs/playbooks/](docs/playbooks/index.md): procedures, so far only the
  [real tests](docs/playbooks/real-tests.md) the owner runs, whose
  [script](scripts/real-tests.zsh) walks through the installs and records each
  result.

## 🔒 Security

Please report problems privately, as [SECURITY.md](SECURITY.md) describes,
rather than in a public issue.

## 🤝 Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## 📄 License

[MIT](LICENSE)
