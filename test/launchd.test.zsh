#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the daily job is written and loaded in order, and that a job that isn't
# working is noticed.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/launchd.zsh"
source "${LIB_DIR}/logging.zsh"

# Stands in for the clock, leaving every other use of date alone.
date() {
  if [[ ${1} == +%s ]]; then
    print -r -- "${FAKE_NOW}"

    return 0
  fi

  command date "$@"

  return "$?"
}

# Stands in for launchctl, failing for the subcommands a test names.
launchctl() {
  record_call "launchctl $*"
  succeeds "${1}"

  return "$?"
}

# Stands in for plutil, checking the file for real unless a test says it fails.
plutil() {
  record_call "plutil $*"

  if ! succeeds plutil; then
    return 1
  fi

  command plutil "$@"

  return "$?"
}

# Tests loading the job.
test_install() {
  describe "install_agent"
  test_case "replaces the loaded job with the new one"

  # Given - no job loaded yet, which makes the unload fail
  typeset -ga FAILING=(bootout)

  # When - installing it
  call install_agent /repo/bin/updater

  # Then - that's no problem, and the file is checked before it's loaded
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" \
    "Installed test.agent; see: pam-duo-macos-updater status" "${CALL_OUTPUT}"
  expect_equal "calls" "launchctl bootout gui/test/test.agent
plutil -lint -s ${AGENT_PLIST}
launchctl bootstrap gui/test ${AGENT_PLIST}" "$(read_calls)"
  expect_contains "script" "<string>/repo/bin/updater</string>" \
    "$(read_if_present "${AGENT_PLIST}")"

  return 0
}

# Tests what stops the job from loading.
test_install_failures() {
  describe "install_agent, when it fails"
  test_case "says why"

  # When/Then - launchd refuses it
  typeset -ga FAILING=(bootstrap)
  call install_agent /repo/bin/updater
  expect_equal "load" "1" "${CALL_STATUS}"
  expect_equal "load's reason" "launchd refused to load ${AGENT_PLIST}" \
    "${last_error}"

  # When/Then - the file is invalid, so it's never loaded
  typeset -ga FAILING=(plutil)
  rm -f -- "${SANDBOX}/calls"
  call install_agent /repo/bin/updater
  expect_equal "plist" "1" "${CALL_STATUS}"
  expect_equal "plist's reason" "generated an invalid ${AGENT_PLIST}" \
    "${last_error}"
  expect_missing "calls" "bootstrap" "$(read_calls)"

  test_case "leaves the loaded job alone when it can't write"

  # When/Then - the plist has nowhere to go
  rm -f -- "${SANDBOX}/calls"
  typeset -g AGENT_PLIST="${SANDBOX}/missing/agent.plist"
  call install_agent /repo/bin/updater
  expect_equal "plist's folder" "1" "${CALL_STATUS}"

  # When/Then - the log folder can't be made
  typeset -g LOG_DIR="/dev/null/logs"
  call install_agent /repo/bin/updater
  expect_equal "log folder" "1" "${CALL_STATUS}"
  expect_equal "calls" "" "$(read_calls)"

  return 0
}

# Tests a job that has never succeeded.
test_never_succeeded() {
  describe "warn_if_unmonitored, with no success yet"
  test_case "allows a new job some time"

  # Given - a job installed at the stand-in clock's own time
  touch -t 202612230426 "${AGENT_PLIST}"

  # When/Then - it's only noted
  call warn_if_unmonitored
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "The daily Duo check hasn't succeeded yet." \
    "${CALL_OUTPUT}"

  test_case "warns once that time is up, or when it was never installed"

  # When/Then - a job from an hour before
  touch -t 202612230326 "${AGENT_PLIST}"
  call warn_if_unmonitored
  expect_equal "old" "1" "${CALL_STATUS}"
  expect_contains "old's output" "has never succeeded" "${CALL_OUTPUT}"

  # When/Then - no job at all
  rm -f -- "${AGENT_PLIST}"
  call warn_if_unmonitored
  expect_equal "none" "1" "${CALL_STATUS}"
  expect_contains "none's output" "has never succeeded" "${CALL_OUTPUT}"

  return 0
}

# Tests what's written for launchd.
test_plist() {
  local plist="${SANDBOX}/written.plist"
  local script_path="/R&D <x>/updater"

  describe "write_plist"
  test_case "runs the script's check each day, whatever its path holds"

  # Given - a log folder with characters XML reads as markup
  typeset -g LOG_DIR="/logs & <more>"

  # When - writing it
  call write_plist "${plist}" "${script_path}"

  # Then - it reads back as given
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "label" "test.agent" \
    "$(command plutil -extract Label raw "${plist}")"
  expect_equal "command" \
    "[\"\\/bin\\/zsh\",\"-f\",\"\\/R&D <x>\\/updater\",\"check\"]" \
    "$(command plutil -extract ProgramArguments json -o - "${plist}")"
  expect_equal "schedule" '{"Hour":6}' \
    "$(command plutil -extract StartCalendarInterval json -o - "${plist}")"
  expect_equal "output" "/logs & <more>/check.log" \
    "$(command plutil -extract StandardOutPath raw "${plist}")"
  expect_equal "errors" "/logs & <more>/check.log" \
    "$(command plutil -extract StandardErrorPath raw "${plist}")"

  test_case "refuses to run without its arguments"

  # When/Then - calling each function with none
  expect_needs_arguments escape_xml
  expect_needs_arguments install_agent
  expect_needs_arguments print_plist
  expect_needs_arguments write_plist

  return 0
}

# Tests a job with a success on record.
test_succeeded() {
  describe "warn_if_unmonitored"
  test_case "says nothing while the last success is recent"

  # Given - one right at the limit
  print -r -- "$((FAKE_NOW - STALE_CHECK_SECONDS))" \
    > "${STATE_DIR}/last-check-success"

  # When/Then - all is well
  call warn_if_unmonitored
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  test_case "warns when it isn't loaded, however recent that was"

  # When/Then - launchd doesn't know it
  typeset -ga FAILING=(print)
  call warn_if_unmonitored
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "output" "WARNING: test.agent isn't loaded, so no Duo alerts \
will arrive. Fix it with: pam-duo-macos-updater install" "${CALL_OUTPUT}"

  test_case "warns once the last success is too old"

  # Given - one a second past the limit
  typeset -ga FAILING=()
  print -r -- "$((FAKE_NOW - STALE_CHECK_SECONDS - 1))" \
    > "${STATE_DIR}/last-check-success"

  # When/Then - it says when that was
  call warn_if_unmonitored
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "output" "WARNING: the daily Duo check last succeeded on \
2026-12-23. See: pam-duo-macos-updater status" "${CALL_OUTPUT}"

  return 0
}

run_module_tests "launchd" \
  test_install \
  test_install_failures \
  test_never_succeeded \
  test_plist \
  test_succeeded
exit "$?"
