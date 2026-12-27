# pam-duo-macos-updater

## 0.1.1

### Patch Changes

- 🔧 **repo:** Take the formatter config, changelog format, setup, release steps and PR checks from jj-kit, the owner's shared repo tooling. A release PR now has a check that the owner has reviewed it. Nothing the tool runs changes. (8337b50)
- 🧹 **okf:** Check the project's decision records and references with okf-tools, and move them to OKF v0.3. The owner can now sign a record off from a terminal, a pull request or a dashboard issue. Nothing the tool runs changes. (1c6fee9)
- 📝 **decisions:** Record why the daily check will wait for a running update to end, and list the false alerts it can send until then. (863bb71)
- 📝 **decisions:** Record what should confirm an OpenSSL download besides its own GitHub page: GitHub's lock on the release, or Homebrew's matching checksum. The tool doesn't refuse an unconfirmed download yet. (1b4512b)
- 🏗️ **helper:** Convert the root-owned helper to the repo's code conventions, and rename its module path constant so it no longer shadows zsh's own module search path. It now restores at once if it can't record the run ID, rather than waiting out the timeout, with the same exit status. (7b6446a)
- 📝 **decisions:** Document where `failmode = secure` must sit in Duo's config: only `ikey`, `skey` and `host` may be set above it. Duo stops at the first line it can't read, so a typo above the line can let `sudo` through with no push and no password. The helper doesn't check this yet. (d600f79)
- 📝 **decisions:** Correct what the script's header, the security policy and the helper's record say an approval protects. A changed helper still can't run until you install it, but an edited script could use an approval to run anything as root, and on macOS the command shown in a Duo push can be blank or false. Nothing the tool does changes. (888f69c)
- 📝 **decisions:** Document that the daily check only runs while you're logged in, and that a stopped check shows only when `auto` or `status` runs. The decision record says how the phone will be warned instead. (c489fd0)
- 📝 **decisions:** Document that other accounts on the Mac may be able to read the ntfy topic, from its file or from `ps` while an alert is sent, and how to make the file private. It also says why the state folder should be closed to other accounts under a loose umask. The decision record says how the tool will guard the topic and its own folders. (63ab40f)
- 📝 **decisions:** Record what the 7-day wait should cover: the tarball as well as its release, by the date the file's own server gives it. The tool doesn't check the file's date yet. (56d78a0)
- 🔧 **workflow:** Let the weekly Renovate run open its dependency PRs even when GitHub starts it hours late. Nothing the tool runs changes. (734f149)
- 📝 **decisions:** Document that installs need Duo's `autopush = yes`. Nothing can be typed into the second approval, so without that setting no push arrives and the old module is restored. (0648351)
- 📝 **decisions:** Record what `auto` and `status` will return when something is wrong and needs a person, and document what they return today. Neither command's behavior changes yet. (c21a31c)
- ⬆️ **deps:** Move the development toolchain to pnpm 12.22.0. Node 26 was already what CI installs; nothing the tool runs changes. (78f09d2)

## 0.1.0

### Minor Changes

- 204f6e9: Import the tool, its root-owned helper and its test harness, renamed for this repo with no change in behavior. The harness runs against a compiled stand-in module where none is installed, and `pnpm coverage` reports line coverage.

### Patch Changes

- 9e528cd: Fix a flaky harness check that could send its closing-terminal signal before the helper had swapped the module and set its trap. It now waits until the helper records this run's ID.
- 87212c6: Record why the tool uses Duo rather than another authenticator, such as Google Authenticator, Microsoft Authenticator, Touch ID or a security key.
- 5bd3fe8: Set up the repo's public files, formatter, lint, hooks, CI, Renovate, Changesets, and first draft records. The tool's code isn't imported yet.
