#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves `status` reports everything it can, and which problems make it fail.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# The versions, which `lib/pam_module.zsh` and `lib/releases.zsh` set.
typeset -g module_duo="2.3.0" module_openssl="3.5.9"
typeset -g target_duo="2.3.0" target_openssl="3.5.10"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/status.zsh"

# Stands in for `lib/releases.zsh`.
choose_targets() {
  succeeds choose_targets

  return "$?"
}

# Stands in for `lib/helper.zsh`.
is_helper_current() {
  if ! succeeds is_helper_current; then
    fail "the helper differs"

    return 1
  fi

  return 0
}

# Stands in for launchctl, printing a job as launchd does.
launchctl() {
  print -rl -- "job = {" $'\tstate = not running' $'\tpath = /agent.plist' \
    $'\truns = 4' $'\tlast exit code = 0' $'\t\tstate = nested' "}"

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

# Stands in for `lib/pam_module.zsh`.
read_module_versions() {
  succeeds read_module_versions

  return "$?"
}

# Stands in for `lib/reports.zsh`.
report_held_releases() {
  print -r -- "held releases"

  return 0
}

# Tests a report with a module in place.
test_full_report() {
  describe "show_status, with a module"
  test_case "prints the versions, the job, the alerts and the log's end"

  # Given - a module, a standing alert, and a log of six lines
  : > "${PAM_MODULE_PATH}"
  mkdir -- "${LOG_DIR}"
  touch -- "${STATE_DIR}/alerted-series-ending"
  print -rl -- one two three four five six > "${LOG_DIR}/check.log"

  # When - reporting
  call show_status

  # Then - all of it's there, and the alert alone doesn't fail it
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "installed: OpenSSL 3.5.9, duo_unix 2.3.0
load 12345
newest allowed: OpenSSL 3.5.10, duo_unix 2.3.0
held releases
series checked
--- test.agent
state = not running
runs = 4
last exit code = 0
ALERT standing: series-ending
--- ${LOG_DIR}/check.log
two
three
four
five
six" "${CALL_OUTPUT}"

  return 0
}

# Tests a Mac that has no module.
test_no_module() {
  describe "show_status"
  test_case "has nothing to report without a module"

  # When/Then - it says so, and that's no failure
  call show_status
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "${PAM_MODULE_PATH} is not installed" "${CALL_OUTPUT}"

  return 0
}

# Tests each problem that makes it fail, by the stand-in that fails.
test_problems() {
  local problem
  local -A last_lines=(
    choose_targets "load 12345"
    is_helper_current "pam-duo-macos-updater: the helper differs"
    load_release_state "load 12345"
    read_module_versions "newest allowed: OpenSSL 3.5.10, duo_unix 2.3.0"
    warn_if_unmonitored "WARNING: not watching"
  )

  describe "show_status, with a problem"
  test_case "fails, and still reports the rest"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  for problem in "${(@ko)last_lines}"; do
    # When - reporting with one problem
    typeset -ga FAILING=("${problem}")
    call show_status

    # Then - it fails, says so, and gets to the end
    expect_equal "${problem}" "1" "${CALL_STATUS}"
    expect_contains "${problem}'s output" "${last_lines[${problem}]}" \
      "${CALL_OUTPUT}"
    expect_contains "${problem}'s end" "--- ${LOG_DIR}/check.log" \
      "${CALL_OUTPUT}"
  done

  return 0
}

# Tests the marker an unfinished install leaves.
test_unfinished_install() {
  describe "show_status, after an install stopped"
  test_case "fails for an install that never finished"

  # When/Then - its marker is there
  : > "${PAM_MODULE_PATH}"
  : > "${SWAPPED_FLAG}"
  call show_status
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "output" \
    "WARNING: an install didn't finish, so test sudo now" "${CALL_OUTPUT}"

  return 0
}

# Tests versions that can't be found.
test_unknown_versions() {
  describe "show_status, with no versions"
  test_case "doesn't claim versions it couldn't find"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  # When/Then - the module can't be read
  typeset -ga FAILING=(read_module_versions)
  call show_status
  expect_missing "installed" "installed:" "${CALL_OUTPUT}"

  # When/Then - the releases can't be loaded
  typeset -ga FAILING=(load_release_state)
  call show_status
  expect_missing "available" "newest allowed:" "${CALL_OUTPUT}"

  return 0
}

# Stands in for `lib/releases.zsh`.
warn_if_series_ending() {
  print -r -- "series checked"

  return 0
}

# Stands in for `lib/launchd.zsh`.
warn_if_unmonitored() {
  if ! succeeds warn_if_unmonitored; then
    print -r -- "WARNING: not watching"

    return 1
  fi

  return 0
}

run_module_tests "status" \
  test_full_report \
  test_no_module \
  test_problems \
  test_unfinished_install \
  test_unknown_versions
exit "$?"
