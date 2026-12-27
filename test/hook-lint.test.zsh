#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves which linter the hooks run, and when they refuse for want of one.

typeset -gr REPO_ROOT="${0:A:h:h}"
typeset -gr ZERO_SHA=0000000000000000000000000000000000000000
typeset -g SCRATCH_ROOT=""

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/hook_helpers.zsh"
source "${0:A:h}/hook_lint_helpers.zsh"
source "${0:A:h}/pre_commit_helpers.zsh"
source "${0:A:h}/pre_push_helpers.zsh"

# Tests commits that hold this repo's old lint script, or once did.
test_old_commits() {
  describe "pre-push, with commits from before the package"
  test_case "runs the commit's own scripts/lint.zsh"

  # Given - a checkout with no node_modules, and a commit whose script fails
  use_scratch_hook_home
  new_old_repo 1

  # When - running the hook on it
  run_push_hook

  # Then - it refuses, and the script is what ran
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "message" "the old linter ran" "${HOOK_OUTPUT}"

  # Cleanup
  typeset -g HOOK_HOME="${REPO_ROOT}"

  test_case "refuses a commit that removes the script"

  # Given - a script that passes, then a commit that leaves no linter
  new_old_repo 0
  git_setup rm --quiet -- scripts/lint.zsh
  git_setup commit --quiet --no-verify -m "remove lint"

  # When - running the hook on both commits
  run_push_hook

  # Then - it refuses, saying why
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "message" "nothing can lint it" "${HOOK_OUTPUT}"

  return 0
}

# Tests that pre-commit refuses an index with no config.
test_pre_commit_config() {
  describe "pre-commit, with no linter config in the index"
  test_case "refuses the commit and says why"

  # Given - a staged file in a repo with no config
  new_plain_repo
  stage_notes

  # When - running the hook
  run_hook

  # Then - it refuses, naming the config
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "message" "no zsh-lint.config.zsh" "${HOOK_OUTPUT}"

  return 0
}

# Tests that pre-commit refuses unless the installed version is the one pinned.
test_pre_commit_pin() {
  describe "pre-commit, with another linter version pinned"
  test_case "refuses a different version, naming it"

  # Given - a staged package.json that pins a version nobody has
  new_scratch_repo
  pin_linter 0.0.1
  git_setup add -- package.json

  # When - running the hook
  run_hook

  # Then - it refuses, and says what to do
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "version" "pins 0.0.1" "${HOOK_OUTPUT}"
  expect_contains "advice" "run pnpm install" "${HOOK_OUTPUT}"

  test_case "refuses when nothing is pinned"

  # Given - a commit that deletes package.json
  new_scratch_repo
  git_setup rm --quiet -- package.json

  # When - running the hook
  run_hook

  # Then - it refuses, and says so
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "version" "pins no version" "${HOOK_OUTPUT}"

  return 0
}

# Tests that pre-push only warns about a version other than the one installed.
test_pre_push_pin() {
  describe "pre-push, with another linter version pinned"
  test_case "warns, and passes a clean commit"

  # Given - a clean commit that pins a version nobody has
  new_scratch_repo
  pin_linter 0.0.1
  git_setup commit --quiet --no-verify --all -m pin

  # When - running the hook on it
  run_push_hook

  # Then - it passes, naming the version
  expect_equal "status" "0" "${HOOK_STATUS}"
  expect_contains "warning" "pins 0.0.1" "${HOOK_OUTPUT}"

  test_case "still refuses a finding"

  # Given - a bad commit on top
  commit_test_line "echo hello" bad > /dev/null

  # When - running the hook on both
  run_push_hook

  # Then - it refuses
  expect_equal "status" "1" "${HOOK_STATUS}"

  return 0
}

# Tests the commits around the switch from the script to the package.
test_switch() {
  describe "pre-push, across the switch to the package"
  test_case "runs the package once a commit has a config"

  # Given - a repo that uses the package, and still has a script that fails
  new_scratch_repo
  write_old_lint 1
  git_setup add -- scripts/lint.zsh
  git_setup commit --quiet --no-verify -m "keep the script"

  # When - running the hook on it
  run_push_hook

  # Then - it passes, as the script never ran
  expect_equal "status" "0" "${HOOK_STATUS}"
  expect_missing "message" "the old linter ran" "${HOOK_OUTPUT}"

  return 0
}

# Tests a checkout where nobody ran pnpm install.
test_uninstalled() {
  describe "the hooks, with no linter installed"

  # Setup - a checkout with no node_modules
  use_scratch_hook_home

  test_case "pre-commit refuses, and says what to run"

  # Given - a staged file in a repo that uses the package
  new_scratch_repo
  stage_notes

  # When - running the hook
  run_hook

  # Then - it refuses, naming the command
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "message" "run pnpm install" "${HOOK_OUTPUT}"

  test_case "pre-push refuses, and says what to run"

  # When - running the hook on the repo's one commit
  run_push_hook

  # Then - it refuses, naming the command
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "message" "run pnpm install" "${HOOK_OUTPUT}"

  # Cleanup
  typeset -g HOOK_HOME="${REPO_ROOT}"

  return 0
}

# Tests hooks whose shared files are missing or cut short.
test_unloaded_files() {
  describe "the hooks, with a shared file that doesn't load"
  test_unloaded_hooks "are missing" remove_shared_files
  test_unloaded_hooks "stop partway" cut_shared_files
  test_case "print no zsh warnings, across every test"

  # When/Then - the warnings file the runs above fill is empty
  check_no_hook_warnings

  return 0
}

# Runs every test and reports the totals.
main() {
  test_old_commits
  test_pre_commit_config
  test_pre_commit_pin
  test_pre_push_pin
  test_switch
  test_uninstalled
  test_unloaded_staged_files
  test_unloaded_files

  if ! cd -- "${REPO_ROOT}"; then
    abort_setup "could not return to ${REPO_ROOT}"
  fi

  finish_checks "hook lint"

  return "$?"
}

# zsh skips EXIT on a signal unless the signal's own trap exits.
trap remove_scratch EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

start_scratch
main "$@"
exit "$?"
