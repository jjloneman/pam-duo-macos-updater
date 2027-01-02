# 🤖 AGENTS.md

Conventions for any AI agent (or human) working in this repo. Read top to bottom
before editing.

## 🎯 Purpose of this repo

A zsh tool that keeps a self-built Duo PAM module patched on macOS, with a
two-approval proof and rollback. It's unofficial and not affiliated with Duo or
Cisco. See [README.md](README.md).

- **It stays in zsh.** That decision is recorded in
  [why zsh](docs/decisions/why-zsh.md).
- **The shared plan is
  [issue 1](https://github.com/jjloneman/pam-duo-macos-updater/issues/1).**

## 🗂️ Project layout

- `bin/pam-duo-macos-updater`: the script the user runs, which only reads
  options, runs one subcommand, holds the lock and cleans up, and
  `libexec/pam-duo-macos-updater-root`: the self-contained helper root runs.
- `lib/`: the modules that script loads, by name, so add a new one to its list.
  Only the script defines `zshexit`, as a second one would replace it. Their
  paths, addresses, limits and security settings go only in `lib/paths.zsh`,
  which tests replace.
- `zsh-lint.config.zsh`: how the shared linter checks this repo, and
  `scripts/lint/`: the rules only this repo has.
- `scripts/hooks/`: what the git hooks source.
- `scripts/coverage.zsh`: the coverage tracer, with its line reading in
  `scripts/coverage/`, whose `options.zsh` also reads the test runner's flags.
- `scripts/mutate.zsh`: the mutation spot-check, with its parts in
  `scripts/mutate/` and its list in `test/mutations.txt`. It copies the tree
  with coverage's `tree.zsh`.
- `scripts/real-tests.zsh`: walks the owner through the real installs and
  records the results, with its parts in `scripts/real-tests/`. Never run its
  cases: it replaces the real module. Update its `EXPECTED` list with any change
  to what an install does.
- `scripts/test.zsh`: runs the named test files, or every `test/*.test.zsh`,
  side by side, printing each one's output in order. Test files must not share
  writable state.
  - `--filter <text>` runs only the files whose name contains the text.
  - `--time-limit <seconds>` changes how long each may take before it's stopped,
    300 by default and 1200 under coverage, which takes both flags too.
  - Flags go before file names.
- `test/helpers.zsh`: shared assertions, `test/module_helpers.zsh`: a scratch
  folder, stand-in settings and refusals of real tools for the `lib/` tests, and
  `test/hook_helpers.zsh`: scratch repos and a stub pnpm for the hook tests,
  which stop the run rather than act outside their scratch folder.
- `test/runner_helpers.zsh`: a scratch folder of small test files to run the
  runner on.
- `test/real_tests_helpers.zsh`: a sandbox copy of `scripts/real-tests.zsh` to
  run on a terminal of its own, with the real install code and only `sudo` and
  the build played, by `test/real_tests_stand_in_helpers.zsh`.
  `test/real_tests_part_helpers.zsh` loads its parts for their own tests.
- `test/root_helper_helpers.zsh`: a sandbox copy of the root-owned helper to
  run, with `test/tool_helpers.zsh`: stand-ins for the tools it calls, which
  fail or send a signal at a chosen call.
- `test/verify-files.test.zsh`: checks real compiled files, and the installed
  module where there is one, which CI has none of.
- `test/fixtures/module/`: the C source of the stand-in module that
  `test/verify.test.zsh` compiles.
- `test/fixtures/lint/<rule>/bad*/` and `good*/`: small trees for each of this
  repo's own lint rules, where each must pass or fail on its own, so an easy
  form can't hide a missed hard one. They're excluded from formatting, because
  many are deliberately wrong.
- `docs/decisions/`, `docs/references/`, `docs/playbooks/`: OKF v0.3 bundles,
  with their settings in `okf.config.json`.
- `.claude/skills/okf-*/` and the hook in `.claude/settings.json`: written by
  `okf init`, so never edit them by hand.
- `.githooks/`: `pre-commit` formats staged files and lints an export of the
  index, refusing a partly staged file, and `pre-push` lints an export of every
  commit the push adds, skipping ones from before this repo had a linter. CI
  runs formatting and tests on what's pushed. `pnpm install` turns them on.
- `.changeset/`: pending changesets.
- `.github/workflows/`: `ci.yml`, `release.yml`, `renovate.yml`,
  `owner-approval.yml`, which holds the version PR for the owner's review,
  `scorecard.yml`, which publishes an OpenSSF Scorecard result, and three
  `okf-*-caller.yml` files, which check records and let the owner sign them off.
- `.github/rulesets/main.json`: `main`'s branch rules, kept as code. Editing it
  changes nothing on GitHub until the owner has it applied.

The zsh linter, formatter config, setup action and release steps come from
[jj-kit](https://github.com/jjloneman/jj-kit), the owner's shared repo tooling,
and the record checks from [okf-tools](https://github.com/jjloneman/okf-tools).
[What comes from jj-kit and okf-tools](docs/decisions/repo-tooling.md) says what
stays local and why.

## ✍️ Code conventions

[Zsh scripting rules](docs/references/zsh-scripting-rules.md) has every rule
with its evidence. Read it before writing or reviewing zsh.

- **Entry points** start with `#!/bin/zsh -f` and the standard header. Sourced
  files have no shebang and no execute bit.
- **Names:** functions read as what they do, booleans as questions starting with
  `are`, `can`, `did`, `does`, `has`, `have`, `is`, `should`, `was`, `were` or
  `will` (`is_helper_current`), constants are `SCREAMING_SNAKE_CASE`, and
  functions and locals are `snake_case`. No `data`, `tmp`, `obj`, `val` or
  `res`.
- **Order:** functions, constants, `case` branches and runs of `source` lines
  are sorted, ignoring case, with `main` and a `case` catch-all last. Where
  order carries meaning, an `# Order:` comment directly above says why, and lint
  accepts it.
- **Shape:** 80 columns, 300 lines per file (450 for the helper, which must stay
  one file) and 40 per function, a doc comment on every function, and an
  explicit `return`.
- **Spacing:** a blank line around multi-line statements, and before comments
  and `return`, unless first in the block.
- **Comments:** a comment of three lines or more opens with a sentence, then `-`
  bullets. Bullets may sit together when each fits on one line; once any wraps,
  a blank `#` line separates every bullet.
- **Branches:** every branch is an `if`, because the coverage tracer can't see
  inside `&&` or `||`. `[[ ]]` and `(( ))` may use them internally.
- **Variables:** declared and braced, as in `"${name}"`. The bare forms left are
  `$?` and `"$@"`, and the argument count is always `${#}`.
- **Failures:** check each one. No `err_exit`, and every `case` has a catch-all
  that fails loudly.

### 🧨 Traps found while building this tooling

- **`$0` inside a function is the function's name.** Capture paths at the top
  level, which lint enforces. This once made the test runner find no tests and
  report success, so a runner must also fail on finding nothing.
- **`[[:space:]]#` needs `extended_glob`,** which stays off, and lint rejects
  it. In a lint rule, use the linter's `trim_line`.
- **macOS `mktemp` ignores `TMPDIR` without a template,** so lint requires one.
- **BSD `chmod` doesn't accept `--`,** unlike `rm`, `cp` and `mkdir`.
- **`$'\n'` doesn't expand inside double quotes.** Put it in a constant.
- **The formatter can't parse all valid zsh.** It rejected `${~name}`, glob
  subscripts such as `${(k)a[(R)*x*]}`, and some `[[ ]]` alternations with
  escaped parentheses. Rewrite the form, and never exclude the file.
- **`warn_nested_var` fires on assigning a global from a function.** Use
  `typeset -g` on each assignment.
- **An `EXIT` trap doesn't run on a signal** unless the signal's own trap exits,
  so a script that cleans up also traps `HUP`, `INT` and `TERM`.
- **Before signalling a process in a test, wait for proof its trap is set,** not
  for an earlier marker or a fixed sleep. A test once sent `HUP` while the
  helper's marker still read `pending`, so CI saw 129 rather than 4. Better, let
  a stand-in tool the process is waiting for send it.
- **Declare a function's locals once, before any loop.** Without
  `typeset_silent`, which the standard header sets, a `local` repeated in a loop
  prints its value, which `$( )` then captures.
- **Quoting an `(f)` split turns no lines into one empty item,** as in
  `("${(@f)lines}")`, so a count of 1 can mean none.

## 🧾 Documenting fixes

Future sessions should be able to fail faster than this one did.

- **Document every fix,** in a comment beside the code, in
  [Fixes found in review](docs/decisions/review-fixes.md), or both. Say what
  failed, what prevents it now, and how that's verified.
- **After each fix, ask whether a lint rule or a line here would make the
  mistake impossible,** and add one when it would. A check that can't be
  reliable belongs under "Left to review" instead.

## 🧹 Lint

`pnpm lint` enforces the rules above, and prints `path:line: rule: message`. It
runs `@jjloneman/jj-kit-zsh-lint`, whose
[README](https://github.com/jjloneman/jj-kit/tree/main/packages/zsh-lint#readme)
lists every rule and setting.
[Where the zsh linter lives](docs/decisions/shared-zsh-lint.md) says why.

- **A general rule goes in the package,** and one about this repo alone in
  `scripts/lint/`, with globals starting with `REPO_`.
- **A new rule here needs a fixture.** `test/lint.test.zsh` fails unless this
  repo's rules and `test/fixtures/lint/` match one to one, and each rule catches
  every `bad*` tree and passes every `good*` tree.
- **A new zsh file must match a class** in `zsh-lint.config.zsh`, and a glob in
  `prettier.config.ts`. A test fails when the two differ.
- **Grep-style checks can't fully parse zsh.** If a rule turns out too noisy to
  trust, move it to review and say so in the issue, rather than weakening
  others.
- **No file is exempt from a rule.** Never exempt new code.
- **The hooks need `pnpm install` in each worktree.** `pre-commit` also refuses
  when the staged `package.json` pins another version of the linter than the one
  installed, and `pre-push` warns.
- **Push from a checkout that has `zsh-lint.config.zsh`.** An older one's
  `pre-push` refuses newer commits, as they have no `scripts/lint.zsh`.
- **Left to review:** whether a name describes its value, whether a boolean's
  name starts with one of the question words, whether a failure-modes table is
  complete, and whether a value was checked before reaching `(( ))`.

## 🧪 Tests

Test files follow the owner's vitest shape, which lint's `test_shape` rule
checks.

- **`describe "<unit>"`** opens each `test_*` function, except a shared case
  that takes arguments and runs under its caller's `describe`, and
  **`test_case "<scenario>"`** names each scenario, from `test/helpers.zsh`. A
  failure prints `not ok: <unit> › <scenario> › <check>`, so check names can be
  short.
- **Phase comments** mark each test case: `# Given -`, `# When -`, `# Then -`,
  `# And -` and `# Setup -`, each with a hyphen and what that phase holds, or
  `# When/Then -` where one line acts and asserts. `# Cleanup` may stand alone.
  Each needs a When and a Then.
- **Breathing room:** a blank line before each phase comment, and before each
  `test_case` that doesn't follow `describe`.
- **Shared setup** goes in a sourced `test/<name>_helpers.zsh`, where any test
  cases get the same phase checks.
- **A `lib/` module's test** sources the module once, at the top level, never
  `lib/paths.zsh`, and defines a stand-in for whatever else the module calls.
  [How tests load a module](docs/decisions/test-seam.md) says why.
- **The root-owned helper's tests** run a sandbox copy of it whole, as this
  user. `replace_lines` swaps each line that names a real path, and stops the
  file when one isn't there exactly once. A new constant with a real path in the
  helper needs a line in `use_helper_paths`.
- **Each bug fix adds its own case** to the test file for its stage, from
  `set_faults` and `expect_outcome`.

## ✅ Checks

- **`pnpm check`** checks the zsh version, formats, writes the README's badges,
  checks this file's size, lints, tests and checks the records. Run it once over
  a batch of edits.
  - **`pnpm zsh:version`** fails when `/bin/zsh` is a version the zsh rules
    weren't tested on, and says what to do. `test/zsh-version.test.zsh` holds
    the versions. CI runs it before installing anything, so it can't need a
    package.
  - **`pnpm badges`** writes the row from `package.json` and the workflows, so
    change its settings under `jj-kit.badges` there, never the row.
  - **`pnpm agents:size`** fails once this file passes 24 KiB, since Codex
    silently stops reading at 32 KiB.
  - **`pnpm okf:check`** checks the records, warnings included.
  - **`pnpm okf:callers`** fails when what `okf init` wrote is out of date, such
    as after an okf-tools bump. Run `pnpm exec okf init` to fix it.
- **CI** runs the same checks on a macOS runner, except the record check, which
  has a workflow of its own. It adds `actionlint`, the changeset check, and
  `🚀 Release install`, which rehearses the release job's install.
- **Pin every action by commit SHA,** with its version in a comment, as
  `@<sha> # v1.2.3`, or `@<sha> # <name>@1.2.3` for jj-kit's. Renovate moves
  both parts, and can't read any other form of a jj-kit pin. A Docker image is
  pinned by digest, as `<image>:1.2.3@sha256:<digest>`.
- **`pnpm coverage`** traces the tests and prints line coverage for `bin/`,
  `lib/` and `libexec/`. Lines only a real run can reach go in
  `test/real-only.txt` as `path:line: reason`, and an entry the tests run fails
  it.
  - It traces `lib/*.zsh` and files under `bin/` and `libexec/` with a zsh
    shebang. It inserts a `DEBUG` trap as line 2 of each and counts lines one
    lower, so line 1 must be a shebang or a comment.
  - A copy a test runs is traced only when it keeps the file's name and line
    numbers, as `replace_lines` does, and isn't run through `zsh -c`.
  - The `DEBUG` trap doesn't fire inside a signal trap's handler, so a function
    only a signal runs shows as missed even when a test sends that signal. A
    probe's `HUP` handler ran and exited 4, and none of its lines were traced
    (tested 2026-11-11). The helper's `restore_and_exit` is traced only because
    a failed run ID calls it too.
- **`pnpm mutate`** breaks each line in `test/mutations.txt` in a scratch copy,
  one at a time, and fails unless a check fails. CI doesn't run it, so run it
  before any change to the helper is merged, and after changing a listed line or
  its tests.
  - `pnpm mutate <part of a name>` tries only those, and `--check` only checks
    that each entry still applies, as `test/mutate.test.zsh` does in
    `pnpm test`.
  - Tests that stop with no failed check are an error, not a kill.
  - When a mutation survives, add the missing test. `test/real-only.txt` can't
    hold it, as coverage refuses a line the tests run, so one only a real run
    could catch is left out, with a comment in the list saying why.
- **Never bypass hooks** with `--no-verify` without the owner's approval.

## 📝 OKF records

- **Agents write `status: draft`,** and record themselves in `generated`.
- **`verified` needs the owner's approval.** They run `pnpm okf:verify`, check a
  box on the OKF dashboard issue or in a pull request's sign-off comment,
  comment `/okf verify`, run the sign-off workflow by hand, or tell an agent to
  verify named records.
- **An agent never checks a sign-off box, comments `/okf verify` or runs the
  sign-off workflow,** even when signed in as the owner, because GitHub would
  record it as the owner's own. It runs `okf leave-draft` only when the owner
  asks it to leave named drafts.
- **Check a record's `verified` field** before changing the behavior it
  describes.
- **Write records fresh for the public.** Mark each claim as tested, sourced or
  inferred, with a date.
- **Lint checks a record's required fields** and that its bundle's `index.md`
  lists it, since `okf check` passes a record with no `generated`, or a
  signed-off one with no `status`. The git hooks run only lint.

## ✍️ Commit conventions

[Conventional Commits v1.0.0](https://www.conventionalcommits.org/en/v1.0.0/)
with a gitmoji after the colon: `<type>(scope): <gitmoji> <subject>`, imperative
and fully lowercase after the prefix, with a `-` bullet body when needed.

| Type       | Gitmoji | Use for                        |
| ---------- | ------- | ------------------------------ |
| `build`    | 🔨      | build system                   |
| `chore`    | 🧹 / ⬆️ | housekeeping, dependency bumps |
| `ci`       | 🤖      | CI and workflow changes        |
| `config`   | 🔧      | tooling config                 |
| `docs`     | 📝      | documentation and records      |
| `feat`     | ✨      | new feature                    |
| `fix`      | 🔧      | bug fix                        |
| `refactor` | 🏗️      | refactor                       |
| `test`     | 🧪      | tests                          |

- **PRs are squash-merged,** and `main` accepts nothing else. The
  `Co-Authored-By` trailer goes on the squash commit only.

## 🚀 Versioning and releases

[Changesets](https://github.com/changesets/changesets) writes the changelog and
versions. Nothing is published to npm, because `package.json` is `private`.

- **Every PR carries a changeset** (`pnpm changeset`), except Renovate's, the
  version PR and the OKF dashboard's, from `okf-sign-off/dashboard`. `feat` is a
  minor bump and everything else a patch. CI's `🦋 Changeset` job checks it.
- **Write a changeset's summary as plain text,** with no gitmoji or bold label
  in front, because the changelog adds both from the squash commit's subject.
- **`release.yml`** keeps a rolling `chore(release): 🚀 version packages` PR
  open while changesets are pending. Merging it bumps `package.json`, writes
  `CHANGELOG.md`, tags the version and creates a GitHub release.
  - **Its `plan` job decides with read access, and its `release` job acts with
    write access,** installing only `dependencies`. So whatever Changesets loads
    goes there, not in `devDependencies`.
- **The version PR needs two things from the owner,** both on its latest commit:
  1. Approve its waiting workflow runs, which GitHub holds for a PR opened with
     `GITHUB_TOKEN`.
  2. Approve the PR with a review, which `🔏 Owner approval` checks for. A new
     commit needs a new review.

## 🕒 7-day dependency moratorium

No dependency may enter the lockfile until it has been published for at least 7
days. `minimumReleaseAge: 10080` enforces it in `pnpm-workspace.yaml`, and
Renovate waits the same time. Never relax it.

- **The one exception is the owner's own `@jjloneman/*` packages,** and jj-kit's
  actions, which the owner approved on 2026-12-25. What they pull in still
  waits, except in okf-tools' sign-off and dashboard workflows, which install it
  with no lockfile.
- **No git dependencies,** because the moratorium doesn't hold those back.

## 🔐 Public repo rules

- **Never name or link a private repo,** or a private path. Say "a personal
  project."
- **No keys, API hostnames or alert topics, ever.**
- **Before each push,** scan the diff against your private repo list.

## 🛡️ Root and security changes

- **The helper stays one self-contained, root-owned file.** It never sources
  anything this user can write.
- **Exit codes don't change:** 0 proven, 2 refused, 3 restored, 4 restored after
  a signal, 5 restore failed.
- **No environment overrides** for paths or security settings.
- **Give the owner the commands for any root change.** Never read
  `/etc/duo/pam_duo.conf`.
- **Coverage is a tool, not the goal.** Name anything only a real run can prove,
  instead of faking a test.

## 🛑 Deleting things

- **Confirm with the owner before deleting anything the current task didn't
  create:** files, branches, issues or remote state.
- **On a Mac, prefer `trash` over `rm` when deleting by hand,** so a mistake can
  be undone. The scripts' own cleanup of their temporary folders still uses
  `rm`, as `trash` isn't on CI or older Macs.

<!-- okf:start -->
<!-- Written by `okf init` from @jjloneman/okf-tools. Run it again to refresh
this block, and keep the repo's own rules outside it. -->

## OKF records

The Markdown files in the folders that `bundles` lists in the okf config,
`okf.config.json` or the `okf` key of `package.json`, are Open Knowledge Format
records, whose sign-offs okf-tools tracks.

- **Run `okf guide` before you add, edit, move or verify a record**, through the
  repo's package manager, such as `pnpm exec okf guide`. It prints the full
  rules for the installed version, such as which edits need no re-stamp.
- **Start a record with `okf new`**, and re-stamp one you edit, its frontmatter
  included, with `okf touch`. Never type `generated` by hand.
- **When only a file a record cites changed, don't re-stamp it.** If the record
  still holds, tell the person it needs signing off again.
- **Never add or change a `verified` entry yourself.** Run `okf verify --yes`
  only when the person asks, naming the records they approved, and never as a
  side effect of an edit.
- **Run `okf check` after editing records**, and fix the errors it reports in
  them before you hand back.
- **This repo's own rules on a record's `status` and `tags` win** over the
  guide's.

<!-- okf:end -->
