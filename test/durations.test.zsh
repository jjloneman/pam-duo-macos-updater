#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves durations written in words turn into seconds, and that a mistake in one
# fails rather than counting as nothing.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/durations.zsh"

# Tests every unit, and several together.
test_durations() {
  local duration_word
  local -A expected_by_word=(
    days=2 172800
    hours=2 7200
    minutes=2 120
    seconds=2 2
    weeks=2 1209600
  )

  describe "to_seconds"
  test_case "knows every unit"

  for duration_word in "${(@k)expected_by_word}"; do
    # When - converting two of one unit
    call to_seconds "${duration_word}"

    # Then - it prints that many seconds
    expect_equal "${duration_word}" "${expected_by_word[${duration_word}]}" \
      "${CALL_OUTPUT}"
    expect_equal "${duration_word}'s status" "0" "${CALL_STATUS}"
  done

  test_case "adds units together"

  # When - converting one of each
  call to_seconds weeks=1 days=1 hours=1 minutes=1 seconds=1

  # Then - it prints their sum
  expect_equal "sum" "694861" "${CALL_OUTPUT}"

  return 0
}

# Tests words that aren't durations.
test_mistakes() {
  local duration_word

  describe "to_seconds, given a mistake"
  test_case "refuses a value that isn't a whole number"

  for duration_word in days days= days=x days=1.5 days=-1 'days=$(id)' \
    days=1234567890123; do
    # When - converting it after a good word
    call to_seconds hours=1 "${duration_word}"

    # Then - it fails, and prints no total
    expect_equal "${duration_word}" "2" "${CALL_STATUS}"
    expect_equal "${duration_word}'s message" \
      "to_seconds: not a whole number: ${duration_word}" "${CALL_OUTPUT}"
  done

  test_case "refuses a unit it doesn't know"

  # When - converting a misspelled unit
  call to_seconds day=1

  # Then - it fails, naming the word
  expect_equal "status" "2" "${CALL_STATUS}"
  expect_equal "message" "to_seconds: unknown unit: day=1" "${CALL_OUTPUT}"

  test_case "refuses no words at all"

  # When - converting nothing
  call to_seconds

  # Then - it fails, showing how to call it
  expect_equal "status" "2" "${CALL_STATUS}"
  expect_contains "message" "to_seconds needs a unit" "${CALL_OUTPUT}"

  return 0
}

run_module_tests "durations" \
  test_durations \
  test_mistakes
exit "$?"
