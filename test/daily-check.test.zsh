#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the daily check alerts about each problem, in order, and forgets an
# alert once its problem is over.
#
# - test/daily-run.test.zsh has the run around it, which records how it went.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# The release state, which `lib/releases.zsh` sets.
typeset -g duo_listed=true openssl_listed=true
typeset -g installed_duo="2.3.0" installed_openssl="3.5.9"
typeset -g target_duo="2.3.0" target_openssl="3.5.9"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/daily_check.zsh"
source "${LIB_DIR}/logging.zsh"

# Stands in for `lib/alerts.zsh`, printing what would be sent.
alert() {
  print -r -- "alert ${1}, every ${3}: ${2}"
  succeeds alert

  return "$?"
}

# Stands in for `lib/releases.zsh`.
are_releases_listed() {
  [[ ${openssl_listed} == true && ${duo_listed} == true ]]

  return "$?"
}

# Stands in for `lib/releases.zsh`.
choose_targets() {
  succeeds choose_targets

  return "$?"
}

# Stands in for `lib/releases.zsh`.
describe_targets() {
  print -r -- "Ready: ${target_openssl}, ${target_duo}"

  return 0
}

# Stands in for `lib/helper.zsh`.
is_helper_current() {
  if ! succeeds is_helper_current; then
    fail "the helper differs"

    return 1
  fi

  return 0
}

# Stands in for `lib/releases.zsh`. The series is ending only when a test names
# `series_is_supported` as failing, and only within the days to warn in.
is_series_ending() {
  if [[ ${1:-} != "${OPENSSL_SUPPORT_WARNING_DAYS}" ]]; then
    return 1
  fi

  if succeeds series_is_supported; then
    return 1
  fi

  return 0
}

# Stands in for `lib/releases.zsh`.
is_update_ready() {
  if [[ ${target_openssl} != "${installed_openssl}" ]]; then
    return 0
  fi

  return 1
}

# Lists the alerts standing, by name.
list_standing() {
  local -a markers=("${STATE_DIR}"/alerted-*(N:t))

  print -r -- "${markers[*]}"

  return 0
}

# Stands in for `lib/releases.zsh`, printing the cutoff it was given.
load_release_state() {
  print -r -- "load ${1}"
  succeeds load_release_state

  return "$?"
}

# Stands in for `lib/releases.zsh`.
moratorium_cutoff() {
  print -r -- "12345"

  return 0
}

# Stands in for `lib/reports.zsh`.
report_held_releases() {
  print -r -- "held releases"

  return 0
}

# Tests the alerts, and their order.
test_alerts() {
  describe "check_versions"
  test_case "alerts about every problem, in order"

  # Given - all of them at once
  use_every_problem

  # When - checking
  call check_versions

  # Then - each alerts once, with held releases logged before the last
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "load 12345
alert install-interrupted, every 100: An install didn't finish: run \
pam-duo-macos-updater status, then test sudo
alert release-removed, every 100: A release in use is no longer listed: \
OpenSSL 3.5.9 (false), duo_unix 2.3.0 (true)
pam-duo-macos-updater: the helper differs
alert helper-problem, every 100: the helper differs
alert series-ending, every 100: OpenSSL 4.2 support ends 2031-05-09: choose \
its successor in pam-duo-macos-updater
held releases
alert update-ready-3.5.10-2.3.0, every 100: Ready: 3.5.10, 2.3.0. Run update; \
approve 2 pushes." "${CALL_OUTPUT}"

  return 0
}

# Tests what stops the check, and what only fails it.
test_failures() {
  local failing_step

  describe "check_versions, when it fails"
  test_case "tries every alert, then fails if one couldn't be sent"

  # Given - every problem, and alerts that can't be sent
  use_every_problem
  typeset -ga FAILING=("${FAILING[@]}" alert)

  # When - checking
  call check_versions

  # Then - it fails, having tried them all
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "alerts" "5" "$(print -r -- "${CALL_OUTPUT}" \
    | grep -c '^alert ')"

  test_case "stops when the releases can't be read or compared"

  for failing_step in load_release_state choose_targets; do
    # Given - every problem, and one step failing
    use_every_problem
    typeset -ga FAILING=("${failing_step}")

    # When - checking
    call check_versions

    # Then - it fails with no alerts
    expect_equal "${failing_step}" "1" "${CALL_STATUS}"
    expect_equal "${failing_step}'s output" "load 12345" "${CALL_OUTPUT}"
  done

  return 0
}

# Tests that an alert is forgotten once it no longer applies.
test_forgotten_alerts() {
  describe "check_versions, forgetting alerts"
  test_case "forgets each alert once its problem is over"

  # Given - every alert standing, one that isn't its own, and no problems
  use_no_problems
  touch -- "${STATE_DIR}"/alerted-{check-failed,helper-problem} \
    "${STATE_DIR}"/alerted-{install-interrupted,release-removed} \
    "${STATE_DIR}"/alerted-{series-ending,update-ready-3.5.9-2.3.0}

  # When - checking
  call check_versions

  # Then - only the one `check` itself clears is left
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" $'load 12345\nheld releases' "${CALL_OUTPUT}"
  expect_equal "standing" "alerted-check-failed" "$(list_standing)"

  test_case "forgets an alert about other versions while one is ready"

  # Given - an update ready, and alerts about it and an earlier one
  typeset -g target_openssl="3.5.10"
  touch -- "${STATE_DIR}"/alerted-update-ready-{3.5.9,3.5.10}-2.3.0

  # When - checking
  call check_versions

  # Then - only the one for these versions is left
  expect_equal "standing" "alerted-check-failed \
alerted-update-ready-3.5.10-2.3.0" "$(list_standing)"

  return 0
}

# Tests a Mac whose module has gone.
test_missing_module() {
  describe "check_versions, with no module"
  test_case "fails when the module is missing"

  # Given - no module
  use_every_problem
  rm -f -- "${PAM_MODULE_PATH}"

  # When - checking
  call check_versions

  # Then - it fails, saying so, before looking anything up
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" \
    "${PAM_MODULE_PATH} is missing, so Duo can't be approving sudo" \
    "${last_error}"
  expect_missing "lookup" "load" "${CALL_OUTPUT}"

  return 0
}

# Tests a pulled release of either product.
test_removed_release() {
  describe "check_versions, with a release pulled"
  test_case "alerts when only Duo's is gone"

  # Given - nothing else wrong
  use_no_problems
  typeset -g duo_listed=false

  # When - checking
  call check_versions

  # Then - it's the one alert
  expect_equal "output" "load 12345
alert release-removed, every 100: A release in use is no longer listed: \
OpenSSL 3.5.9 (true), duo_unix 2.3.0 (false)
held releases" "${CALL_OUTPUT}"

  return 0
}

# Sets every problem the check looks for.
use_every_problem() {
  : > "${PAM_MODULE_PATH}"
  : > "${SWAPPED_FLAG}"
  typeset -ga FAILING=(is_helper_current series_is_supported)
  typeset -g openssl_listed=false target_openssl="3.5.10"

  return 0
}

# Sets a healthy module, with nothing to install.
use_no_problems() {
  : > "${PAM_MODULE_PATH}"
  rm -f -- "${SWAPPED_FLAG}"
  typeset -ga FAILING=()
  typeset -g duo_listed=true openssl_listed=true target_openssl="3.5.9"

  return 0
}

run_module_tests "daily_check" \
  test_alerts \
  test_failures \
  test_forgotten_alerts \
  test_missing_module \
  test_removed_release
exit "$?"
