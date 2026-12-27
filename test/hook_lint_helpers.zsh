# Scratch checkouts and old commits for the tests of which linter the hooks run.
#
# - Sourced by `test/hook-lint.test.zsh`, after `test/hook_helpers.zsh`. Its
#   hook runs come from `test/pre_commit_helpers.zsh` and
#   `test/pre_push_helpers.zsh`.

# Cuts the hooks' shared files short, as an interrupted checkout could.
cut_shared_files() {
  local shared_file

  for shared_file in "${HOOK_HOME}"/scripts/hooks/*.zsh; do
    if ! print -r -- "typeset -gr LINT_CONFIG_NAME=cut" \
      > "${shared_file}"; then
      abort_setup "could not cut ${shared_file}"
    fi
  done

  return 0
}

# Makes a repo from before the package, whose own lint exits as given.
new_old_repo() {
  if ((${#} != 1)); then
    abort_setup "new_old_repo needs a status"
  fi

  new_plain_repo

  if ! mkdir -- scripts; then
    abort_setup "could not make scripts"
  fi

  write_old_lint "${1}"

  if ! git_setup add -- scripts; then
    abort_setup "could not stage the old lint"
  fi

  if ! git_setup commit --quiet --no-verify -m tooling; then
    abort_setup "could not commit the old lint"
  fi

  return 0
}

# Removes the hooks' shared files, as a sparse checkout could.
remove_shared_files() {
  rm -rf -- "${HOOK_HOME:?}/scripts/hooks"

  return "$?"
}

# Runs pre-push on the current commit as a new branch, and records its output
# and status.
run_push_hook() {
  local head_commit hook_output
  local -i hook_status

  head_commit="$(git_setup rev-parse HEAD)"
  hook_output="$(run_pre_push origin "" \
    "refs/heads/a ${head_commit} refs/heads/a ${ZERO_SHA}" 2>&1)"
  hook_status="$?"
  typeset -g HOOK_OUTPUT="${hook_output}"
  typeset -gi HOOK_STATUS="${hook_status}"

  return 0
}

# Tests that both hooks refuse once their shared files are broken.
test_unloaded_hooks() {
  if ((${#} != 2)); then
    print -r -- "test_unloaded_hooks needs a scenario and a function" >&2

    return 2
  fi

  # Setup - a checkout whose shared files are broken, and a staged file
  use_scratch_hook_home
  "${2}"
  new_scratch_repo
  stage_notes

  test_case "pre-commit refuses when they ${1}"

  # When - running the hook
  run_hook

  # Then - it refuses, naming the folder
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "message" "could not load all of" "${HOOK_OUTPUT}"

  test_case "pre-push refuses when they ${1}"

  # When - running the hook
  run_push_hook

  # Then - it refuses, naming the file
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "message" "could not load all of" "${HOOK_OUTPUT}"

  # Cleanup
  typeset -g HOOK_HOME="${REPO_ROOT}"

  return 0
}

# Tests that pre-commit refuses when only its own shared file is missing.
test_unloaded_staged_files() {
  describe "pre-commit, with staged_files.zsh alone missing"
  test_case "refuses the commit and says why"

  # Given - a checkout without that one file, and a staged file
  use_scratch_hook_home

  if ! rm -- "${HOOK_HOME:?}/scripts/hooks/staged_files.zsh"; then
    abort_setup "could not remove staged_files.zsh"
  fi

  new_scratch_repo
  stage_notes

  # When - running the hook
  run_hook

  # Then - it refuses, naming the folder
  expect_equal "status" "1" "${HOOK_STATUS}"
  expect_contains "message" "could not load all of" "${HOOK_OUTPUT}"

  # Cleanup
  typeset -g HOOK_HOME="${REPO_ROOT}"

  return 0
}

# Points HOOK_HOME at a copy of the hooks in a checkout with no node_modules.
use_scratch_hook_home() {
  local hook_home

  if ! hook_home="$(mktemp -d "${SCRATCH_ROOT}/home.XXXXXX")"; then
    abort_setup "mktemp failed"
  fi

  if ! mkdir -- "${hook_home}/scripts"; then
    abort_setup "could not make the hooks' scripts folder"
  fi

  if ! cp -R -- "${REPO_ROOT}/.githooks" "${hook_home}"; then
    abort_setup "could not copy the hooks"
  fi

  if ! cp -R -- "${REPO_ROOT}/scripts/hooks" "${hook_home}/scripts"; then
    abort_setup "could not copy the hooks' shared files"
  fi

  typeset -g HOOK_HOME="${hook_home}"

  return 0
}

# Writes a stand-in for the old scripts/lint.zsh, which says that it ran.
write_old_lint() {
  if ((${#} != 1)); then
    abort_setup "write_old_lint needs a status"
  fi

  if ! print -rl -- "# Stands in for the old linter." \
    'print -r -- "the old linter ran" >&2' "exit ${1}" \
    > scripts/lint.zsh; then
    abort_setup "could not write the old lint"
  fi

  return 0
}
