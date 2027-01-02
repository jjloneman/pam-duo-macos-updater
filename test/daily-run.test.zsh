#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the daily run records a success, and alerts when the check fails.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/daily_check.zsh"
source "${LIB_DIR}/logging.zsh"

# Stands in for `lib/alerts.zsh`, printing what would be sent.
alert() {
  print -r -- "alert ${1}, every ${3}: ${2}"

  return 0
}

# Stands in for the check itself, which test/daily-check.test.zsh covers.
check_versions() {
  print -r -- "checking"

  if ! succeeds check_versions; then
    fail "no module"

    return 1
  fi

  return 0
}

# Stands in for the clock, and for the dates in the log.
date() {
  if [[ ${1} == +%s ]]; then
    print -r -- "${FAKE_NOW}"

    return 0
  fi

  print -r -- "today"

  return 0
}

# Stands in for the script's own lock, printing how long it would wait.
take_lock() {
  print -r -- "take_lock ${1:-with no limit}"

  if ! succeeds take_lock; then
    fail "another run has the lock"

    return 1
  fi

  return 0
}

# Tests a check that fails.
test_failure() {
  describe "run_daily_check, when the check fails"
  test_case "alerts with the reason, and records the failure, not a success"

  # Given - a check that fails, and the time of an earlier success
  typeset -ga FAILING=(check_versions)
  print -r -- "5" > "${STATE_DIR}/last-check-success"

  # When - running it
  call run_daily_check

  # Then - it alerts sooner than for a problem, and keeps the old time
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "output" "today check starting
take_lock 13
checking
pam-duo-macos-updater: no module
alert check-failed, every 50: Daily check failed: no module" "${CALL_OUTPUT}"
  expect_equal "marker" "5" "$(< "${STATE_DIR}/last-check-success")"
  expect_equal "state" "last-check-failure last-check-success" \
    "$(print -r -- "${STATE_DIR}"/*(N:t))"

  return 0
}

# Tests a check whose turn never comes.
test_held_lock() {
  describe "run_daily_check, when another run keeps the lock"
  test_case "alerts without checking anything, and records no success"

  # Given - a lock that's never free, and the time of an earlier success
  typeset -ga FAILING=(take_lock)
  print -r -- "5" > "${STATE_DIR}/last-check-success"

  # When - running it
  call run_daily_check

  # Then - it reads nothing, and says why it gave up
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "output" "today check starting
take_lock 13
pam-duo-macos-updater: another run has the lock
alert check-failed, every 50: Daily check failed: another run has the lock" \
    "${CALL_OUTPUT}"
  expect_equal "marker" "5" "$(< "${STATE_DIR}/last-check-success")"

  return 0
}

# Tests a check that works.
test_success() {
  describe "run_daily_check"
  test_case "records when it worked, and forgets an earlier failure"

  # Given - a failure on record, with its alert still standing
  touch -- "${STATE_DIR}"/{alerted-check-failed,last-check-failure}

  # When - running it
  call run_daily_check

  # Then - it logs both ends, and only the success is left
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "today check starting
take_lock 13
checking
today check finished" "${CALL_OUTPUT}"
  expect_equal "marker" "${FAKE_NOW}" "$(< "${STATE_DIR}/last-check-success")"
  expect_equal "state" "last-check-success" \
    "$(print -r -- "${STATE_DIR}"/*(N:t))"

  return 0
}

run_module_tests "daily run" \
  test_failure \
  test_held_lock \
  test_success
exit "$?"
