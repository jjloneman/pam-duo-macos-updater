#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the script passes on the options a subcommand takes, refuses any other
# before running anything, and prints its usage when asked.
#
# - Every run is of a copy whose subcommands each print their name and exit 7.

# What to run, and why each is refused.
#
# - The arguments are quoted as in a shell.
typeset -grA REFUSED_RUNS=(
  "--reinstall rebuild" "put the subcommand before --reinstall"
  "auto --reinstall" "no such command: auto --reinstall"
  "build --" "no such command: build --"
  "build --force" "no such command: build --force"
  "check --ignore-moratorium" "no such command: check --ignore-moratorium"
  "install rebuild" "no such command: install rebuild"
  "install-helper --reinstall" "no such command: install-helper --reinstall"
  "rebiuld --reinstall" "no such command: rebiuld --reinstall"
  "rebuild ''" "no such command: rebuild ''"
  "rebuild '--reinstall --ignore-moratorium'"
  "no such command: rebuild '--reinstall --ignore-moratorium'"
  "rebuild --reinstall=true" "no such command: rebuild --reinstall=true"
  "status --reinstall" "no such command: status --reinstall"
)

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/entry_point_helpers.zsh"
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"

# Tests asking for the usage.
test_help() {
  local copy="${SANDBOX}/copy" help_option
  local script="${SANDBOX}/copy/bin/pam-duo-macos-updater"

  describe "bin/pam-duo-macos-updater, asked for its usage"
  make_stub_copy "${copy}" ""
  mkdir -- "${SANDBOX}/home"

  for help_option in --help -h; do
    test_case "prints it for ${help_option}, and makes no folders"

    # When - asking
    call run_script "${script}" "${help_option}"

    # Then - it isn't an error, and goes to stdout
    expect_equal "status" "0" "${CALL_STATUS}"
    expect_contains "output" "Usage: " "${CALL_OUTPUT}"
    expect_equal "stdout" "${CALL_OUTPUT}" \
      "$(run_script "${script}" "${help_option}" 2> /dev/null)"
    expect_equal "folders" "" "$(print -r -- "${SANDBOX}"/home/*(ND))"
  done

  test_case "runs nothing when a subcommand is given too"

  # When - asking after an option
  call run_script "${script}" rebuild --reinstall --help

  # Then - only the usage is printed
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_contains "output" "Usage: " "${CALL_OUTPUT}"
  expect_missing "rebuild" "build_or_rebuild:" "${CALL_OUTPUT}"

  return 0
}

# Tests the options that are taken.
test_options() {
  local copy="${SANDBOX}/copy"
  local script="${copy}/bin/pam-duo-macos-updater"

  describe "bin/pam-duo-macos-updater, reading options"
  make_stub_copy "${copy}" ""
  test_case "passes both options on, in either order"

  # When/Then - neither, one, both, then one twice
  call run_script "${script}" build
  expect_equal "neither" "build_or_rebuild: build false false" "${CALL_OUTPUT}"
  call run_script "${script}" rebuild --reinstall
  expect_equal "one" "build_or_rebuild: rebuild false true" "${CALL_OUTPUT}"
  call run_script "${script}" build --reinstall --ignore-moratorium
  expect_equal "both" "build_or_rebuild: build true true" "${CALL_OUTPUT}"
  call run_script "${script}" rebuild --ignore-moratorium --ignore-moratorium
  expect_equal "twice" "build_or_rebuild: rebuild true false" "${CALL_OUTPUT}"

  return 0
}

# Tests arguments that can't be used.
test_refusals() {
  local arguments copy="${SANDBOX}/copy" unknown_subcommand
  local script="${SANDBOX}/copy/bin/pam-duo-macos-updater"

  describe "bin/pam-duo-macos-updater, given what it can't use"
  make_stub_copy "${copy}" ""
  test_case "says which option it doesn't take, and runs nothing"

  for arguments in "${(@k)REFUSED_RUNS}"; do
    # When - running it with them, split as a shell would
    call run_script "${script}" "${(@Q)${(z)arguments}}"

    # Then - it says why first, then how to run it
    expect_equal "${arguments}" "2" "${CALL_STATUS}"
    expect_equal "${arguments}, reason" \
      "pam-duo-macos-updater: ${REFUSED_RUNS[${arguments}]}" \
      "${CALL_OUTPUT%%$'\n'*}"
    expect_contains "${arguments}, usage" "Usage: " "${CALL_OUTPUT}"
  done

  test_case "prints the usage for an unknown subcommand, or an empty one"

  for unknown_subcommand in statuses ""; do
    # When/Then - it's an error
    call run_script "${script}" "${unknown_subcommand}"
    expect_equal "'${unknown_subcommand}'" "2" "${CALL_STATUS}"
    expect_contains "'${unknown_subcommand}', output" "Usage: " \
      "${CALL_OUTPUT}"
  done

  return 0
}

run_module_tests "entry point options" \
  test_help \
  test_options \
  test_refusals
exit "$?"
