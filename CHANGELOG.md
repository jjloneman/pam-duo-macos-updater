# pam-duo-macos-updater

## 0.2.0

### Minor Changes

- ✨ **lint:** Lint the project's zsh with the owner's shared linter, `@jjloneman/jj-kit-zsh-lint`, in place of the script it began as here. A stopped test or coverage run no longer leaves its own temporary files behind. Nothing the tool runs changes. (e5f8caf)

### Patch Changes

- 🔧 **tool:** Fix six known issues. An install now refuses to start where Touch ID could pass the second approval in Duo's place, which is only before macOS 26. The daily check and an update wait for each other instead of overlapping. A build removes the folders that stopped ones left behind. An option a subcommand doesn't take is refused rather than ignored, and `--help` works. Releases are read past the first page when the installed one isn't on it. Duo's version is read from the name the module sends, so another library's can't be mistaken for it. (bf8b300)
- 🔧 **helper:** Keep the marker of an unfinished install across a restart, so an unproven module is still reported and the next install still restores the proven one. The marker is now beside the module rather than in `/var/run`, and both it and the kept module are written to disk before the swap. Run `pam-duo-macos-updater install-helper` to get this. If `/var/run/pam-duo-macos-updater-swapped` exists, an earlier install never finished, and that file is no longer looked at, so move it with `sudo mv /var/run/pam-duo-macos-updater-swapped /usr/local/lib/pam/pam_duo.so.swapped`. The next install then restores the proven module first. (551af4d)
- 🏗️ **lib:** Move the script's support functions into modules in `lib/`, with no change to what it does. The script now needs that folder beside `bin/`, so link to it rather than copying the file. If a module is missing or broken, it says which and stops. (0201feb)
- 🧪 **harness:** Add `pnpm mutate`, which breaks each safety-critical line in turn and fails unless a test notices. Nothing the tool runs changes. (425e6d6)
- 🔧 **test:** Stop the project's test runner from sometimes passing a test that printed a zsh scope warning, and print each test's output in the order it was written. Nothing the tool runs changes. (5cd78f2)
- 📝 **playbook:** Add the playbook for the real tests, which the owner runs with real root, real Duo pushes and real launchd. Nothing the tool runs changes. (6dfa28f)
- 🔧 **helper:** Refuse to install under a Duo config that Duo itself would fail open on, such as one with a typo above `failmode = secure`. Only `ikey`, `skey` and `host` may be set above that line, and no line may be indented or 199 bytes or longer. Run `pam-duo-macos-updater install-helper` to get this check. (fa7c537)
- 🔧 **status:** Make `auto` and `status` report everything that needs a person, and return 1 for it. Both now count a daily check whose last run failed, an install that never finished, a helper that's missing or different, an installed release that's no longer listed, OpenSSL's series within 30 days of the end of its support, and a missing module on a Mac that was set up for Duo. An install that's still running is no longer called unfinished. Problems go to stderr, and what the Mac can tell alone comes before the release lookup. (b711bcb)
- 🔧 **helper:** Restore the proven module before the helper refuses an install for anything it reads. If an earlier install never finished, a later one that the helper refused for another reason, such as a bad Duo config, used to leave the unproven module live. A refused install also no longer leaves its copy of the new module behind, and its message no longer says that nothing changed. Run `pam-duo-macos-updater install-helper` to get this, as installs are refused until you do. (4e75512)
- 🧪 **real:** Add `scripts/real-tests.zsh`, which walks the owner through the real installs, checks each result and records it. Nothing the tool runs changes. (bc376cb)
- 🏗️ **lib:** Move the rest of the script into modules in `lib/`, leaving `bin/pam-duo-macos-updater` to read options, take the lock and clean up. Nothing it does changes, but an error zsh itself prints may name another function than before. (27bdfd1)
- 🧪 **harness:** Replace the imported test harness with tests of the root helper at every step, including each failure and signal it handles, and of the script and helper together. The test runner can now run only the files whose names match, and stops one that hangs. Nothing the tool runs changes. (a8e8162)
- 🤖 **checks:** Fail CI and `pnpm check` when `/bin/zsh` is a version this repo's zsh rules weren't tested on, saying what to rerun and how to let the version through for now. (06cb4a8)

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
