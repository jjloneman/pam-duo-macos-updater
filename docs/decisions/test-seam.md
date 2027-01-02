---
type: Decision
title: "How tests load a module"
description:
  "A test sources a module from lib directly and defines stand-ins for whatever
  it calls, and one file holds every setting the modules use, for tests to
  replace."
tags:
  - coverage
  - lib
  - modules
  - paths
  - sandbox
  - sourcing
  - stubs
  - testing
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T15:58:46Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-28T10:56:36Z" }
  - { by: "human:jjloneman", at: "2026-12-28T13:58:43Z" }
  - { by: "human:jjloneman", at: "2027-01-02T15:29:41Z" }
  - { by: "human:jjloneman", at: "2027-01-02T17:02:49Z" }
sources:
  - id: entry-point
    resource: ../../bin/pam-duo-macos-updater
    title: The script, which loads the modules
  - id: module-helpers
    resource: ../../test/module_helpers.zsh
    title: What the module tests share
  - id: paths
    resource: ../../lib/paths.zsh
    title: The settings
  - id: root-helper-helpers
    resource: ../../test/root_helper_helpers.zsh
    title: What the root-owned helper's tests share
---

# How tests load a module

`bin/pam-duo-macos-updater` was one file, so a test could only run a patched
copy of all of it. [#18] and [#19] moved all but its options, lock and cleanup
into `lib/`. This is how tests reach them without touching a real module, helper
or phone.

## Decision

- **A module's test sources that module itself,** from `lib/`, and runs its
  functions in its own shell.
  - It defines a stand-in function for each thing the module calls from another
    module or outside, such as `alert`, `curl` or `date`. A function wins over a
    command of the same name.
  - It sources `durations` and `logging` as they are, since neither reaches
    anything real.
  - **Rejected: run the whole script for every test.** It would show each
    message as a user sees it, but most failures can't be caused from outside.
    The test harness imported with the tool did this, and ran 63% of the
    script's lines (Tested 2026-12-28). [#4] replaced it.
  - **Rejected: put fake commands first on `PATH`.** That harness did this too.
    The script sets its own `PATH`, so each copy has to have that line patched,
    and a missed patch runs the real command.
  - A few tests still run the whole script this way, in
    `test/whole-script.test.zsh`, for what only shows when the modules run
    together, such as the script loading zsh's `is-at-least` for them.
  - The tests of `scripts/real-tests.zsh`, the owner's script for the real
    installs, run a copy of it the same way. It answers a person at a terminal,
    so they give it one. Its `sudo` and its build are stand-ins, and the install
    and the root-owned helper are copies of the real ones.
- **The root-owned helper is run whole, as a sandbox copy,** with stand-in tools
  first on its `PATH`.[^root-helper-helpers]
  - What matters there is what each failure or signal leaves in place, which
    only a whole run shows. Its failures can be caused from outside, as nearly
    every step is a command.
  - A missed patch can't reach a real path. `replace_lines` stops the test file
    unless each line it replaces is there exactly once, and each stand-in
    refuses a path outside the sandbox.
  - The stand-ins send the signals themselves, while the helper waits for them,
    so no test guesses when to.
- **`lib/paths.zsh` holds every path, address, limit and security setting the
  modules use,** so a test replaces them in one place.[^paths]
  - A module's test never sources it. `test/module_helpers.zsh` sets the same
    names to a scratch folder, and one it leaves out stops the test, as an unset
    variable is an error.[^module-helpers]
  - A sandbox copy of the whole script gets a changed `lib/paths.zsh`, and
    changes to the script too, which the recipe below lists.
  - **Rejected: environment variables for the paths.** Tests would need no copy,
    but anything able to set the script's environment could then point it at
    another module or helper. The signed-off
    [helper record](root-owned-helper.md) rules them out.
- **The script loads its modules by name,** from the `lib/` beside its own real
  path, and stops if one doesn't load.[^entry-point]
  - **Rejected: load every file in `lib/`.** A new module would need no list,
    but a missing one would go unnoticed until something called it, and a stray
    file would run.
  - A test removes each file in `lib/` in turn and checks that the script stops,
    so a module can't be left out of the list.
- **The four settings the root-owned helper repeats,** the module's path, the
  two markers and OpenSSL's config folder, are compared by a test, as the helper
  sources nothing.
- **A module is given the script's own path as an argument,** since only the
  script knows it and `lib/paths.zsh` holds every other path. The launchd job is
  the one thing that needs it.

## Rules for a module's test

- **Source each module once, at the top of the file.**
  - Inside a function, the line `pnpm coverage` adds to each module warns about
    scope, which fails the run.
  - A second time, zsh stops at the first read-only constant (both Tested
    2026-12-28).
- **Define stand-ins after sourcing,** so a module can't replace one.
  - `test/module_helpers.zsh` already refuses `sudo`, `launchctl`, `curl`, `cc`
    and `make`, so a test that forgets one fails rather than running the real
    command. That can't cover a command run through `env` or by its full path.
- **Check globals after calling a function directly,** as `call` in
  `test/module_helpers.zsh` does. `$( )` runs it in another shell, which loses
  them, `last_error` included.

## Consequences

- **Tests run modules under the same options as the script,** the standard ones
  every zsh file here sets.
- **A stand-in can hide a wrong name,** as a test that defines what a module
  calls passes even when no module defines it. So one test loads every module
  and looks up each function they call, and checks that none is defined twice.
- **A script copied without `lib/` stops working.** A link to it works.
- **The probes in issues filed before the move need changing:** they patch
  `readonly` lines in the script, which now stops when it finds no `lib/`.
  1. Copy `bin/` and `lib/` side by side into the sandbox.
  2. Patch the settings in the copy's `lib/paths.zsh`, whose lines start with
     `typeset -gr`. The helper's expected owner is one, `HELPER_OWNER_MODE`.
  3. Patch the `path=` line in the copy of the script, as fake commands on
     `PATH` are otherwise skipped and the real `sudo`, `curl` and `launchctl`
     run. `replace_script_lines` in `test/whole_script_helpers.zsh` does this
     and the step above. Patch the check for a terminal in the copy's
     `lib/terminal.zsh` where a probe needs one.
  4. Check that every patch took, and stop if one didn't, as `replace_lines`
     does.
  5. Keep the functions-only copy of the script in the sandbox's `bin/`, cut
     from its `main "$@"` line on.
  6. Use the new names:
     - `is_helper_current` for `helper_is_current`;
     - `is_series_ending` for `series_ending`;
     - `is_swap_done` for `swap_is_done`;
     - `is_update_ready` for `update_ready`;
     - `run_daily_check` for `check`;
     - `show_status` for `status`;
     - `update_if_ready` for `auto`.

## Not verified

- **The launchd job finding `lib/`.** Loading through a link, from another
  folder and from a path with spaces is Tested (2026-12-28), but no job has run
  it since the move.

[^entry-point]: The script, which loads the modules.

[^module-helpers]: What the module tests share.

[^paths]: The settings.

[^root-helper-helpers]: What the root-owned helper's tests share.

[#4]: https://github.com/jjloneman/pam-duo-macos-updater/issues/4
[#18]: https://github.com/jjloneman/pam-duo-macos-updater/issues/18
[#19]: https://github.com/jjloneman/pam-duo-macos-updater/issues/19
