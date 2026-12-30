#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the root-owned helper refuses arguments the script would never pass,
# and that each of its functions checks its own.

# What the helper prints when it's called wrongly.
typeset -gr HELPER_USAGE="Usage: pam-duo-macos-updater-root <module> \
<checksum> <run-id>"

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# Runs one of the helper's functions with no arguments, in a shell of its own.
call_helper_function() {
  (
    source "${SANDBOX}/loaded/pam-duo-macos-updater-root"
    "${1:?}"
  )

  return "$?"
}

# Copies the helper with a line added, in a shell of its own, as a line the copy
# mustn't have stops the shell.
copy_with_line() {
  (
    make_helper_copy "${SANDBOX}/extra" 'umask 022' "umask 022; ${1:?}"
  )

  return "$?"
}

# Tests arguments the script would never pass.
test_arguments() {
  local arguments
  local zeros="${(l:64::0:):-}"
  local -a argument_lists=(
    "one"
    "two ${zeros}"
    "four ${zeros} run.1 more"
    "capital ${zeros[1,63]}A run.1"
    "short ${zeros[1,63]} run.1"
    "long ${zeros}0 run.1"
    "slash ${zeros} run/1"
  )

  describe "pam-duo-macos-updater-root"
  test_case "prints its usage for arguments the script never passes"

  # Given - an install that would work
  prepare_install

  for arguments in "${argument_lists[@]}"; do
    # When - running it with one of them
    run_helper "${(@s: :)arguments}"

    # Then - it only prints the usage
    expect_outcome 2 old none none
    expect_equal "${arguments%% *}" "${HELPER_USAGE}" "${HELPER_OUTPUT}"
  done

  return 0
}

# Tests that no copy of the helper runs with a real path in it.
test_copy_guard() {
  local extra_line

  describe "make_helper_copy"
  test_case "stops at a real path, however it's quoted"

  for extra_line in 'X=/etc/duo/x' "X='/var/run/x'" 'X="/Library/x"'; do
    # When - copying the helper with that line in it
    call copy_with_line "${extra_line}"

    # Then - it stops, and shows the line
    expect_equal "status for ${extra_line}" "1" "${CALL_STATUS}"
    expect_contains "line" "${extra_line}" "${CALL_OUTPUT}"
  done

  return 0
}

# Tests that each function checks how it was called, as main always passes the
# right number and so never shows it.
test_function_arguments() {
  local step_function
  local -A expected_statuses=(
    are_arguments_valid 1
    stage_module 1
    swap_and_prove 2
    swap_in 1
  )

  describe "pam-duo-macos-updater-root, function by function"
  test_case "refuses to run without its arguments"

  # Given - a copy that only defines its functions
  make_helper_copy "${SANDBOX}/loaded" 'main "$@"' '' 'exit $?' ''

  for step_function in "${(@ko)expected_statuses}"; do
    # When - calling one with none
    call call_helper_function "${step_function}"

    # Then - it says so
    expect_equal "${step_function}" "${expected_statuses[${step_function}]}" \
      "${CALL_STATUS}"
    expect_contains "${step_function}'s message" "${step_function} needs" \
      "${CALL_OUTPUT}"
  done

  return 0
}

# Tests run IDs that hold no word, or two.
test_run_ids() {
  local run_id
  local zeros="${(l:64::0:):-}"

  describe "pam-duo-macos-updater-root, given a run ID"
  test_case "prints its usage for an empty run ID, or one with a space"

  # Given - an install that would work
  prepare_install

  for run_id in "" "run 1"; do
    # When - running it with that ID
    run_helper module "${zeros}" "${run_id}"

    # Then - it only prints the usage
    expect_equal "status for '${run_id}'" "2" "${HELPER_STATUS}"
    expect_equal "output for '${run_id}'" "${HELPER_USAGE}" "${HELPER_OUTPUT}"
  done

  return 0
}

run_module_tests "root helper arguments" \
  test_arguments \
  test_copy_guard \
  test_function_arguments \
  test_run_ids
exit "$?"
