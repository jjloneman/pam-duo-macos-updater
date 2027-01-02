---
type: Decision
title: "Fixes found in review"
description:
  "What code reviews and the owner's review found wrong in this repo's lint,
  test and coverage tooling and its helper, what prevents each now, and how
  that's verified, so similar work can fail faster."
tags:
  - coverage
  - false-pass
  - git-hooks
  - linting
  - review
  - testing
  - zsh
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T13:20:37Z" }
verified:
  - { by: "human:jjloneman", at: "2026-11-11T22:29:32Z" }
  - { by: "human:jjloneman", at: "2026-12-27T23:31:45Z" }
  - { by: "human:jjloneman", at: "2026-12-28T18:52:25Z" }
  - { by: "human:jjloneman", at: "2026-12-31T06:05:58Z" }
  - { by: "human:jjloneman", at: "2027-01-02T12:35:34Z" }
  - { by: "human:jjloneman", at: "2027-01-02T15:29:41Z" }
---

# Fixes found in review

Six rounds of code review on
[issue 1](https://github.com/jjloneman/pam-duo-macos-updater/issues/1) kept
finding the same kinds of mistake, so this records them for anyone writing
similar tooling.

## Decision

- **Git hook fixes are documented in the hooks themselves,** guard by guard,
  each marked Tested or Probed. See `.githooks/pre-commit` and
  `.githooks/pre-push`.
- **Everything else that went wrong is listed here,** with what prevents it now.
- **After each fix, a lint rule or an `AGENTS.md` line is considered,** as
  [AGENTS.md](../../AGENTS.md#-documenting-fixes) requires.

The rows below that name `scripts/lint.zsh`, its scanner, its general rules or
the legacy list are history. That code and its tests moved to the owner's shared
linter, as [Where the zsh linter lives](shared-zsh-lint.md) says.

## Silent passes

These were the most serious, because a broken check looked like a clean run.

| What failed                                                                                       | What prevents it now                                                   | Verified by                                        |
| :------------------------------------------------------------------------------------------------ | :--------------------------------------------------------------------- | :------------------------------------------------- |
| A test runner used `$0` inside a function, found no tests and reported success                    | The runner fails on finding none, and `no_argzero_in_function`         | Lint fixture                                       |
| Lint exited 0 for a missing root, an empty root or an unreadable file                             | Exit 2 through `tool_error`                                            | Exit-code tests                                    |
| A rule file that failed to load removed its rules and lint still exited 0                         | `load_rule_file` checks that each file's last function arrived         | Test                                               |
| A failed `grep` was hidden by `pipe_fail`, so a broken rule reported nothing                      | `report_pattern` runs its two greps separately                         | Test                                               |
| A rule with no bad fixture passed with zero checks                                                | Each rule needs `bad*` and `good*` trees, which must have been scanned | `test/lint.test.zsh`                               |
| A signal test watched an empty folder, because macOS `mktemp` ignores `TMPDIR` without a template | `mktemp_has_template`                                                  | Lint fixture, and removing the trap fails the test |
| A "fixed" commit in a test still failed lint, so two guards could break unnoticed                 | The commit is clean, and each guard was mutation-checked               | Mutation                                           |

## Lint reading zsh wrongly

| What failed                                                                  | What prevents it now                                                                       |
| :--------------------------------------------------------------------------- | :----------------------------------------------------------------------------------------- |
| A here-string or `<<` shift read as a heredoc, blanking the rest of the file | `mask.awk` tracks `<<<` and arithmetic, including inside double quotes and continued lines |
| A quoted or hyphenated heredoc delimiter was misread                         | `mask.awk` accepts any quoted or backslashed delimiter                                     |
| `[[:space:]]#` never matched, because it needs `extended_glob`               | `trim_line`, and `no_glob_repeat_hash`                                                     |
| `$'\n'` inside double quotes stayed literal                                  | A `NEWLINE` constant, noted in AGENTS.md                                                   |
| `"${(oj: :)x}"` joined without sorting                                       | Sort first, then join                                                                      |
| A test or bracket class hid `&&` on later lines                              | `strip_tests.awk` opens tests only at a word start, and keeps `$(...)` visible             |
| A continued line or multi-line array hid a declaration                       | Statement view, joining `\` and open parentheses                                           |
| A one-line function or stray `{ }` block misaligned function lengths         | Ends are recorded only while a function is open                                            |
| A same-line `case` branch stopped lint                                       | The branch stack is guarded                                                                |

## Failures left unchecked

| What failed                                                                                                          | What prevents it now                                                  |
| :------------------------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------- |
| A failed setup step left a hook test running in the real repo, as `cd -- ""` succeeds and stays put                  | `abort_setup` and a scratch-folder guard, and `unchecked_cd`          |
| Inherited `GIT_DIR` aimed a hook test at the real repo                                                               | `start_scratch` clears `git rev-parse --local-env-vars`               |
| Global git config changed test results                                                                               | `GIT_CONFIG_GLOBAL=/dev/null` and `GIT_CONFIG_NOSYSTEM=1`             |
| Scope warnings were printed and ignored                                                                              | The test runner and hook tests fail on them                           |
| Hook tests copied all of `scripts/`, so the legacy list named files their repos lacked, and lint failed every commit | `new_scratch_repo` copies only `scripts/lint.zsh` and `scripts/lint/` |

## Found in issue 2

Five reviews of the coverage tool, the test runner and the import found these.
Coverage rows are verified by `test/coverage.test.zsh`, and the plist row by
`test/launchd.test.zsh`. The harness in these sections was one test file
imported with the tool, which issue 4 replaced with a test file per subject.

| What failed                                                                                                                                                                              | What prevents it now                                                                                                                        |
| :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------ |
| A line like `((waited += 1))` ended in `)`, read as a case pattern, and left the totals                                                                                                  | A line starting with `(` is always a statement                                                                                              |
| An empty branch such as `*) ;;` counted as a line the tests missed, though the trap never fires                                                                                          | `) ;;` endings are structure                                                                                                                |
| A real-only entry on a comment, or on a path that only ended like a traced file, passed silently                                                                                         | Each entry must name a traced path exactly, and a statement, or coverage fails                                                              |
| Coverage ran tests without the runner's scope-warning check                                                                                                                              | Coverage runs tests through `scripts/test.zsh`                                                                                              |
| Coverage had its own copy of lint's statement scanner                                                                                                                                    | It uses `load_views` from `scripts/lint/scan.zsh`, and joins lines ending in a pipe or `&&` itself, so lint's findings keep their own lines |
| The launchd plist put the repo's path into XML unescaped, so `&` or `<` in a folder broke it                                                                                             | `write_plist` escapes both paths                                                                                                            |
| An interrupted test run left its test files running, as background jobs in a script ignore SIGINT                                                                                        | `scripts/test.zsh` stops each file's whole process tree on INT or TERM, which `test/runner.test.zsh` checks                                 |
| The runner printed a file's stdout and stderr as two blocks                                                                                                                              | Each file has one log, which its stdout and stderr both go to directly, as [issue 74's section](#found-in-issue-74) says                    |
| A `(pattern)` case line counted as a statement                                                                                                                                           | Inside a case block, a `(word)` line with nothing after it but `;;` is structure, and elsewhere it's a subshell                             |
| Coverage would insert zsh into a non-zsh script under `bin/` or `libexec/`                                                                                                               | Only `lib/*.zsh` and files with a zsh shebang are traced                                                                                    |
| Two harness runs at once shared one fixed sandbox and cleared each other's                                                                                                               | Each test file makes its own with `mktemp`, and removes it on exit                                                                          |
| Test files started as background jobs inherited ignored SIGINT, so their signals acted differently than when run alone                                                                   | Each job restores INT and QUIT first, which `test/runner.test.zsh` checks                                                                   |
| A run stopped by TERM exited 130, as if interrupted                                                                                                                                      | TERM exits 143 and INT 130                                                                                                                  |
| The runner's interrupt check could send TERM before the traps were set                                                                                                                   | It waits for the slow test file to start                                                                                                    |
| A real-only line listed twice silently kept only the last reason                                                                                                                         | A repeated entry fails the run                                                                                                              |
| Once scratch repos stopped copying `scripts/test.zsh`, the pre-push "bad middle commit" setup couldn't make its fix commit, so it tested a bad tip, and a symlink test linked to nothing | The fix removes the file and stops loudly if it can't commit, and the symlink points at `scripts/lint.zsh`                                  |
| Imported comments renamed past 80 columns, with the files exempt from `line_width`                                                                                                       | Lint checks comment width in legacy files too, trailing comments included                                                                   |
| `test_shape` flagged prose starting with a phase word, and closed a test case at any `}`                                                                                                 | Near misses count only inside a test case, and only a `}` in column 0 ends one                                                              |
| A test function without `describe` reported failures under the previous one's unit                                                                                                       | Lint requires `describe` in each `test_*` function with test cases, unless it takes arguments as a shared case                              |
| A coverage test case reused the previous case's scratch copy                                                                                                                             | It copies a fresh fixture                                                                                                                   |
| A comment between two `source` lines let them go unsorted                                                                                                                                | Comment lines keep the run going                                                                                                            |
| A test case outside a `test_*` function was reported at line 0                                                                                                                           | Only `test_*` functions need `describe`                                                                                                     |
| The trailing-comment check flagged long legacy code with a short comment                                                                                                                 | Only a comment that starts before column 80 is measured                                                                                     |

- **No lint rule added:** each is a fault in one tool's logic rather than a
  pattern a rule could catch.

## Found in issue 15

A docs-only PR's CI run failed two harness checks, which passed on re-run.

| What failed                                                                                                                                                                                                                                   | What prevents it now                                                                                                       | Verified by                                                                                                                                                       |
| :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The closing-terminal case waited only for the swapped marker to exist, but the helper writes it as `pending` before setting its trap and moving the module in, so CI compared too early and sent `HUP` that killed the helper with 129, not 4 | The case waits, for up to 30 seconds, until the marker holds this run's ID, and checks that it got there before signalling | Stalling the helper after `pending` failed the old wait every time and passes the new one, and 60 runs side by side under CPU load all passed (tested 2026-11-11) |

- **An `AGENTS.md` trap line was added** rather than a lint rule, because
  whether a wait proves a trap is set needs reading the code it waits on.

## Found in issue 17

Converting the helper took it off the legacy list, and `pnpm coverage` then
failed although `pnpm check` passed.

| What failed                                                                                                                                                                                  | What prevents it now                                                                           | Verified by                                                                                              |
| :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :--------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------- |
| Lint's test of the repo linted the traced scratch copy, where coverage inserts a 267-column trap as line 2 of each file, so the first converted file failed `line_width` only under coverage | Coverage exports `COVERAGE_REPO_ROOT`, and that test lints the untraced original when it's set | `pnpm coverage` failed on the converted helper before the change and passed after it (tested 2026-11-11) |

- **No lint rule added:** it was the test's choice of folder, not a pattern in
  the code.

## Found in issue 68

Planning the switch to the shared linter found these.

| What failed                                                                                                                                                                            | What prevents it now                                                              | Verified by                                                                                            |
| :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------- | :----------------------------------------------------------------------------------------------------- |
| `scripts/coverage.zsh` and four test files trapped only `EXIT`, and `scripts/test.zsh` and `test/lint.test.zsh` had no `HUP`, so a closed terminal could leave their temporary folders | Each traps `HUP`, `INT` and `TERM` too, and exits                                 | `test/runner.test.zsh` for the runner, and a probe that signals each of the others (tested 2026-12-27) |
| A stopped test run left a `warnings.XXXXXX` file, as each test file's job is killed before its own `rm`                                                                                | The runner makes no such file since issue 74, only a log folder, which it removes | `test/runner.test.zsh`                                                                                 |

- **A lint rule for the traps is planned** in the shared linter, in
  [jj-kit#294].
- **The imported harness trapped only `EXIT`,** so a stopped run left its
  sandbox folder (tested 2026-12-27). Issue 4 removed it, and the tests that
  replaced it use `test/module_helpers.zsh`, which traps `HUP`, `INT` and `TERM`
  too, and removes the folder.

## Found in issue 74

A check in `test/coverage.test.zsh` failed at random, because the runner
sometimes passed a test file that had printed a scope warning.

| What failed                                                                                                                                                                                                    | What prevents it now                                                                                                                    | Verified by                                                                                                                 |
| :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------------- |
| The runner sent stderr to a warnings file and to the log with two redirects, which zsh's `multios` option copies in a process the shell doesn't wait for, so it could read the file before the warning arrived | The runner searches the one log that stdout and stderr both go to directly, with no copy                                                | With 40 busy loops running, the two redirects missed the warning in 18 of 300 runs, and one log in none (tested 2026-12-28) |
| The same copy put stdout and stderr lines out of order                                                                                                                                                         | The same                                                                                                                                | `test/runner.test.zsh` writes 10 pairs of lines and expects their exact order, which fails if the copy returns              |
| A test file whose log couldn't be read or printed passed, and its output was lost                                                                                                                              | The runner fails it, and prints with `cat`, as zsh's `print` returns 0 when stdout is closed and nothing is written (tested 2026-12-28) | `test/runner.test.zsh`                                                                                                      |

- **The runner searches everything a test prints,** the owner's choice on
  2026-12-28. A test that prints a warning's words on stdout therefore fails
  too, as one log can't tell the two apart. None did when this was chosen.
- **Rejected: keep stderr in a file of its own, and print it after stdout.**
  Only real error output could then fail a test, and it missed no warning in 300
  runs. But every error line would be printed after all the normal ones, away
  from what caused it, which is the "two blocks" fault listed under issue 2.
- **Rejected: keep copying stderr, but wait for the copy to end.** It also
  missed no warning in 300 runs, and only error output could fail a test. But
  lines were in order in just 1 of those runs, and a test that left something
  running held up the whole run until that ended, 4 seconds in the trial.
- **Rejected: sleep before reading the file.** It would only make the miss
  rarer.
- **No lint rule added:** `scripts/test.zsh` was the only file with two
  redirects of one output, and the order check fails if they come back there.

## Found in issue 4

Replacing the harness showed tests and guards that could pass without checking
anything.

| What failed                                                                                                                                                | What prevents it now                                                                                                                                                    |
| :--------------------------------------------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Eight stand-in settings in `test/module_helpers.zsh` held the real values, so a module that wrote one out instead of reading its setting would have passed | Each differs from the real one, and `test/paths.test.zsh` fails, by name, on any that matches                                                                           |
| A test function moved in its file was left out of the list at the end, so it never ran and the file still passed                                           | `run_module_tests` fails when the file defines a `test_*` function it wasn't given. Taking one out of a list failed that file (tested 2026-12-30)                       |
| A test file that hung would have held up the whole run with no message                                                                                     | The runner stops each file at a time limit and names it, which `test/runner-options.test.zsh` checks                                                                    |
| The check that the helper's copy names no real path saw only double-quoted ones                                                                            | It sees a path however it's quoted, and `test/root-helper-arguments.test.zsh` adds one of each kind                                                                     |
| The whole-script tests' copy of the script could have run the real `sudo` or `launchctl`                                                                   | `test/whole_script_helpers.zsh` puts refusals of both first on its path, and fails a test that calls one. Only `launchctl print` gets an answer, as it just reads a job |

- **No lint rule added:** each is checked by running the tests, which also
  covers a value or a list that's built as it runs.

## Found in issue 27

The helper checked everything else before it looked for an unfinished install.

| What failed                                                                               | What prevents it now                                                                 | Verified by                                                            |
| :---------------------------------------------------------------------------------------- | :----------------------------------------------------------------------------------- | :--------------------------------------------------------------------- |
| A refusal for an unrelated reason, such as a bad Duo config, left an unproven module live | `main` restores right after taking the lock, before `is_safe_to_swap` reads anything | `test/root-helper-leftover.test.zsh`, and a mutation that checks first |
| A refusal after staging left `pam_duo.so.new` behind                                      | `swap_and_prove` and `swap_in` remove it                                             | `expect_no_leftovers` in each such case, and two mutations             |
| The script said "nothing changed" after a refusal that had restored the old module        | It says the new module wasn't installed                                              | `test/reports.test.zsh` and `test/helper-handoff.test.zsh`             |

- **No lint rule added:** the order of two calls depends on what they do, so a
  mutation in `test/mutations.txt` guards it instead.

## Why

- **Lint and tests are what the rest of this project trusts,** so a false pass
  costs more than a false alarm.
- **Grep-style checks can't fully parse zsh.** Writing down what they got wrong
  shows where the next gap is likely to be.

## Consequences

- **One check can't be reliable, and stays with review:** whether `$'...'` sits
  inside double quotes, which the masked views can't tell apart.
- **Not added as lint rules:** requiring a check on every external command,
  which would flag nearly every line, and requiring tests to clear git's
  variables, which one helper file already does.

## Not verified

- The issue 1 rows were found before the tool was imported. The rows from issue
  2 on have run against it.

[jj-kit#294]: https://github.com/jjloneman/jj-kit/issues/294
