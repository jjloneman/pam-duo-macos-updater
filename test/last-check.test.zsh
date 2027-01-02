#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves a failed daily check is noticed, however it failed, until one succeeds.
#
# - test/launchd.test.zsh has a job that isn't loaded, or hasn't succeeded
#   lately.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What the stand-in launchd says about the job, a line each.
typeset -ga JOB_LINES=()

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

# Checks the job, and that it warns about the last check or doesn't.
#
# - It takes the check's name, then `warns` or `quiet`.
expect_last_check() {
  call warn_if_unmonitored

  if [[ ${2} == warns ]]; then
    expect_equal "${1}" "1" "${CALL_STATUS}"
    expect_equal "${1}'s output" "WARNING: the last daily Duo check failed, \
and none has succeeded since. Try it with: pam-duo-macos-updater check" \
      "${CALL_OUTPUT}"
  else
    expect_equal "${1}" "0" "${CALL_STATUS}"
    expect_equal "${1}'s output" "" "${CALL_OUTPUT}"
  fi

  return 0
}

# Stands in for launchctl, printing the job as launchd does.
launchctl() {
  print -rl -- "job = {" "${JOB_LINES[@]}" $'\t\tlast exit code = 9' "}"

  return 0
}

# Sets when the last check succeeded, and when launchd's last run last wrote to
# its log, in seconds before the stand-in clock's time.
set_check_times() {
  mkdir -p -- "${LOG_DIR}"
  print -r -- "$((FAKE_NOW - ${1}))" > "${STATE_DIR}/last-check-success"
  touch -t "$(command date -r "$((FAKE_NOW - ${2}))" +%Y%m%d%H%M.%S)" \
    "${LOG_DIR}/check.log"

  return 0
}

# Tests a check that says it failed.
test_recorded_failure() {
  describe "warn_if_unmonitored, after a check recorded a failure"
  test_case "warns even when launchd has forgotten that run"

  # Given - that record, a recent success, and a job loaded since
  set_check_times 60 120
  touch -- "${STATE_DIR}/last-check-failure"
  typeset -ga JOB_LINES=($'\tlast exit code = (never exited)')

  # When/Then - it counts until a check clears it
  expect_last_check "recorded" warns
  rm -f -- "${STATE_DIR}/last-check-failure"
  expect_last_check "cleared" quiet

  test_case "refuses to run without its arguments"

  # When/Then - calling each function with none
  expect_needs_arguments did_last_run_fail
  expect_needs_arguments warn_if_last_check_failed

  return 0
}

# Tests each way launchd says how the last run ended.
test_run_endings() {
  local ending

  describe "warn_if_unmonitored, going by launchd"

  # Given - a success before launchd's last run
  set_check_times 120 60

  test_case "says nothing about a run that worked, or none yet"

  for ending in "last exit code = 0" "last exit code = (never exited)" \
    "runs = 1"; do
    # When/Then - it ended that way
    typeset -ga JOB_LINES=($'\tstate = not running' $'\t'"${ending}")
    expect_last_check "${ending}" quiet
  done

  test_case "warns about a run that failed, however launchd writes that"

  for ending in "last exit code = 1" "last exit code = 127" \
    "last exit code = 78: EX_CONFIG" "last terminating signal = Killed: 9"; do
    # When/Then - it ended that way
    typeset -ga JOB_LINES=($'\tstate = not running' $'\t'"${ending}")
    expect_last_check "${ending}" warns

    # When/Then - another run has started since, and might work
    typeset -ga JOB_LINES=($'\tstate = running' $'\t'"${ending}")
    expect_last_check "${ending}, running" quiet
  done

  return 0
}

# Tests whether a success came after launchd's last run.
test_success_since() {
  local marker_text

  describe "warn_if_unmonitored, after launchd's run failed"
  typeset -ga JOB_LINES=($'\tlast exit code = 1')

  test_case "stops warning once a later check succeeds"

  # When/Then - it succeeded a second after that run, or in the same second
  set_check_times 60 61
  expect_last_check "later" quiet
  set_check_times 60 60
  expect_last_check "same second" warns

  test_case "warns when it can't tell which came first"

  # When/Then - that run left no log
  rm -f -- "${LOG_DIR}/check.log"
  expect_last_check "no log" warns

  for marker_text in "" "soon" "10000000000000000000"; do
    # Given - a marker that isn't a time, or is cut short into a later one
    set_check_times 60 61
    print -r -- "${marker_text}" > "${STATE_DIR}/last-check-success"

    # When/Then - it proves nothing
    call warn_if_last_check_failed "${(F)JOB_LINES}"
    expect_equal "marker: ${marker_text}" "1" "${CALL_STATUS}"
  done

  # When/Then - there's no marker
  rm -f -- "${STATE_DIR}/last-check-success"
  call warn_if_last_check_failed "${(F)JOB_LINES}"
  expect_equal "no marker" "1" "${CALL_STATUS}"

  return 0
}

run_module_tests "last check" \
  test_recorded_failure \
  test_run_endings \
  test_success_since
exit "$?"
