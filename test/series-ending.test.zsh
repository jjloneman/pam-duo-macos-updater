#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves when the end of OpenSSL's support is warned about, and when it counts
# as a problem.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/release_helpers.zsh"
source "${LIB_DIR}/durations.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/releases.zsh"

# Stands in for the clock, leaving every other use of date alone.
date() {
  if [[ ${1} == +%s ]]; then
    print -r -- "${FAKE_NOW}"

    return 0
  fi

  command date "$@"

  return "$?"
}

# Sets the stand-in clock to some days before the support ends.
#
# - The end is midnight on that day, but `date -j -f %F` fills in the time of
#   day it runs at, so an edge is only tested to within a day.
set_days_left() {
  local ends_at

  ends_at="$(command date -j -f "%F %T" "${OPENSSL_SUPPORT_ENDS} 00:00:00" +%s)"
  typeset -gi FAKE_NOW=$((ends_at - ${1} * DAY_SECONDS))

  return 0
}

# Tests a call that can't do anything.
test_arguments() {
  describe "is_series_ending"
  test_case "refuses to run without its arguments"

  # When/Then - calling it with none
  expect_needs_arguments is_series_ending

  return 0
}

# Tests the warning as the end comes closer.
test_warning() {
  local days_left
  local -A expected_statuses=(89 0 30 0 28 1 -1 1)

  describe "warn_if_series_ending"
  test_case "says nothing until 90 days before"

  # Given - a day more than that to go
  set_days_left 91

  # When/Then - it's quiet
  call warn_if_series_ending
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  test_case "warns from then on, and fails from 29 days before"

  for days_left in "${(@k)expected_statuses}"; do
    # Given - that many days to go
    set_days_left "${days_left}"

    # When/Then - it names the series and the day
    call warn_if_series_ending
    expect_equal "${days_left} days" "${expected_statuses[${days_left}]}" \
      "${CALL_STATUS}"
    expect_contains "${days_left} days' output" \
      "WARNING: OpenSSL 4.2 support ends 2031-05-09" "${CALL_OUTPUT}"
    expect_equal "${days_left} days' stdout" "" \
      "$(warn_if_series_ending 2> /dev/null)"
  done

  return 0
}

run_module_tests "series ending" \
  test_arguments \
  test_warning
exit "$?"
