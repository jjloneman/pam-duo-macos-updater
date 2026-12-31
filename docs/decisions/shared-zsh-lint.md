---
type: Decision
title: "Where the zsh linter lives"
description:
  "The zsh linter that began here is now the owner's jj-kit-zsh-lint package.
  This repo keeps a config, three rules of its own and git hooks that run the
  installed package."
tags:
  - exemptions
  - git-hooks
  - jj-kit
  - linting
  - local-rules
  - npm
  - pre-commit
  - pre-push
  - zsh
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-30T19:44:48Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-27T23:31:45Z" }
  - { by: "human:jjloneman", at: "2026-12-28T13:58:43Z" }
  - { by: "human:jjloneman", at: "2026-12-31T06:05:58Z" }
---

# Where the zsh linter lives

This repo's zsh linter was written here, and other zsh repos of the owner's
wanted it. It now ships from [jj-kit](https://github.com/jjloneman/jj-kit), the
owner's public repo of shared tooling, as the npm package
`@jjloneman/jj-kit-zsh-lint`, and this repo installs it. [#68] has the plan.

## Decision

- **The engine and the general rules are in the package,** with their fixtures
  and tests. The owner chose jj-kit on 2026-12-25.
  - **Rejected: leave it here for others to copy.** Each fix would be made once
    per copy, and the copies would drift.
  - **Rejected: a repo of its own.** The name would be clearer, but it's one
    more repo's rules, releases and scanning to keep up, for one package.
  - **Rejected: publish it from this repo.** A general tool's releases would mix
    with a security tool's.
  - **Rejected: a git dependency.** This repo bans them, as the 7-day wait can't
    hold them back.
- **Three rules stay here,** in `scripts/lint/`: `okf_frontmatter` and
  `okf_index` for this repo's records, and `test_shape` for its tests. The
  package loads them as local rules.
  - Their global names start with `REPO_`, so a later version of the package is
    unlikely to use the same ones.
- **The settings are a zsh file,** `zsh-lint.config.zsh`, which the linter
  sources.
  - **Rejected: JSON.** Zsh can't parse it, and the hooks' pinned `PATH` has no
    Node.
- **No file is exempt.** The imported script and test harness were, in the
  config, which named the issue that would end each one, until [#19] converted
  the script and [#4] replaced the harness.
  - **Rejected: keep `scripts/lint-legacy.txt`.** It would need code here to
    turn the list into exemptions, written only to be deleted.
- **The git hooks run this checkout's installed linter** on an export of what's
  being committed or pushed, with the export's own config.
  - **Both refuse** when the linter isn't installed, and say to run
    `pnpm install`.
  - **`pre-commit` also refuses another version** than the one the staged
    `package.json` pins, since CI installs that one and could disagree.
  - **`pre-push` only warns about another version.** A branch that bumps the
    linter partway pins two, so refusing would block that push for good.
- **`pre-push` picks the linter by what each commit holds:**

  | The commit has                          | `pre-push`       |
  | :-------------------------------------- | :--------------- |
  | `zsh-lint.config.zsh`                   | runs the package |
  | only `scripts/lint.zsh`, the old script | runs that script |
  | neither, though its history had one     | refuses          |
  | neither, ever                           | skips            |

## Why

- **The switch changed almost nothing lint finds.** Over 145 fixture trees and
  every commit on `main`, 22 of them, the old script and the package reported
  the same lines and rules, except one: the package also found a missing blank
  line in `scripts/test.zsh`, since fixed (Tested 2026-12-27, with 0.1.0).
  - A comment over 80 columns is now reported as `comment_width`, which was part
    of `line_width`. The comparison counted the two as one, and left out the
    rules that didn't move to the package.
  - The package adds two rules, `exemption` and `unclassified_file`, which check
    the config itself.
- **It can be used without the 7-day wait,** because the owner's own packages
  skip it, as [What comes from jj-kit and okf-tools](repo-tooling.md) says, and
  this one has no dependencies (Tested 2026-12-27).
- **`plutil` reads the pinned version,** as macOS has it and the hooks have no
  Node. `-expect string` makes it fail on anything but text (Tested 2026-12-27).

## Consequences

- **A rule fix takes two steps:** a release of the package, then a version bump
  here. A bump that finds something new fails its own CI until that's fixed.
- **A newer linter can refuse an older commit** that hasn't been pushed, since
  the installed version checks it. Rebase that commit onto one that passes.
- **Every clone and worktree needs `pnpm install`** before its hooks pass. They
  needed nothing installed for lint before.
- **A checkout from before the switch can't push a commit from after it.** Its
  `pre-push` sees that `scripts/lint.zsh` is gone and refuses. Bring the
  checkout up to date first.
- **`scripts/coverage.zsh` shares the package's scanner,** which its README
  documents as public, so a change there can change what coverage counts.
- **Lint runs only on macOS.** The package's README says it exits 2 anywhere
  else, so CI lints on a macOS runner.

## Not verified

- **A Renovate bump of the package,** which hasn't happened yet.

[#4]: https://github.com/jjloneman/pam-duo-macos-updater/issues/4
[#19]: https://github.com/jjloneman/pam-duo-macos-updater/issues/19
[#68]: https://github.com/jjloneman/pam-duo-macos-updater/issues/68
