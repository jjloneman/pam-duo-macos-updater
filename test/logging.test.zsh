#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves failures keep their reason, and build steps run clean and are logged.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"

# Tests what a build step can see, and where its output goes.
test_build_step() {
  local -x CFLAGS="-DFROM_OUTSIDE"
  local log_file="${SANDBOX}/build.log"

  describe "run_step"
  test_case "runs in its folder, with only the clean environment"

  # When - running steps that print where they are and what they were given
  call run_step "${log_file}" "${SANDBOX}/state" pwd
  call run_step "${log_file}" "${SANDBOX}/state" env

  # Then - the log has each command, then its output, and no CFLAGS
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "log" "+ pwd
${SANDBOX}/state
+ env
HOME=${HOME}
PATH=${CLEAN_PATH}
LC_ALL=C" "$(< "${log_file}")"

  # And - nothing is printed, and this shell stays where it was
  expect_equal "output" "" "${CALL_OUTPUT}"
  expect_missing "folder" "${SANDBOX}" "${PWD}"

  return 0
}

# Tests what a failed build step shows.
test_failed_step() {
  local log_file="${SANDBOX}/build.log"

  describe "run_step, when the step fails"
  test_case "shows the end of the log, and why it stopped"

  # When - running a command that prints 25 lines, then fails
  call run_step "${log_file}" "${SANDBOX}" /bin/zsh -fc \
    'print -rl -- line-{1..25}; exit 3'

  # Then - it fails with the last three lines, and names the log
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_missing "line before those" $'line-22\n' "${CALL_OUTPUT}"
  expect_contains "last three lines" $'line-23\nline-24\nline-25\n' \
    "${CALL_OUTPUT}"
  expect_contains "reason" "full log: ${log_file}" "${last_error}"

  test_case "never runs in the wrong folder"

  # When - running a step in a folder that isn't there
  call run_step "${log_file}" "${SANDBOX}/missing" touch "${SANDBOX}/ran"

  # Then - it fails before the command runs
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "command" "" "$(print -r -- "${SANDBOX}"/ran(N))"

  test_case "refuses to run without its arguments"

  # When/Then - calling it with none
  expect_needs_arguments run_step

  return 0
}

# Tests how a failure and a log line print.
test_messages() {
  describe "fail and log"
  test_case "fail prints the reason, keeps it, and returns 1"

  # When - failing with two words, one with spaces and a backslash
  call fail "can't read" 'a  file\n'

  # Then - the reason is printed and kept exactly as given
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "output" 'pam-duo-macos-updater: can'\''t read a  file\n' \
    "${CALL_OUTPUT}"
  expect_equal "reason" 'can'\''t read a  file\n' "${last_error}"

  test_case "log puts the date and time first"

  # When - logging a line
  call log "check" "starting"

  # Then - it starts with when
  expect_equal "status" "0" "${CALL_STATUS}"

  if [[ ${CALL_OUTPUT} != <->-<->-<->\ <->:<->:<->\ "check starting" ]]; then
    fail_check "line" "expected a date, a time and the text: ${CALL_OUTPUT}"
  fi

  return 0
}

run_module_tests "logging" \
  test_build_step \
  test_failed_step \
  test_messages
exit "$?"
