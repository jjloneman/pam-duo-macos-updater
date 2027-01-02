#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves that each new file has a number of its own, and what's made of the
# watcher's notes: how often the module was replaced, and when the old one came
# back.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# Sets when the module was replaced, in seconds after the script started.
set_swaps() {
  local seconds
  local -a times=()

  for seconds in "$@"; do
    times+=("$((SESSION_STARTED + seconds))")
  done

  typeset -gA DETAILS=() OBSERVED=()
  typeset -ga SWAP_TIMES=("${times[@]}")

  return 0
}

# Tests the number that says a file was replaced.
test_file_number() {
  local first_number

  describe "read_file_number"
  test_case "prints 0 for no file, and another number for each new one"

  # When/Then - there's no module
  call_part read_file_number
  expect_equal "missing" "0" "${CALL_OUTPUT}"
  expect_equal "missing's status" "0" "${CALL_STATUS}"

  # When/Then - there is one
  replace_module same
  call_part read_file_number
  first_number="${CALL_OUTPUT}"
  expect_equal "file" "$(stat -f %i "${PAM_MODULE_PATH}")" "${first_number}"

  # When/Then - its contents came again in a new file
  replace_module same
  call_part read_file_number
  expect_missing "new file" " ${first_number} " " ${CALL_OUTPUT} "

  return 0
}

# Tests whether an approval from before the run could still count.
test_fresh() {
  local seconds
  local -A wanted=(0.0 yes 239.5 yes 240.0 no 241.0 no)

  describe "observe_watch, on an earlier approval"
  test_case "only counts a swap in the run's first 240 seconds"

  for seconds in "${(@k)wanted}"; do
    # When/Then - the first swap came then, and a later one doesn't matter
    set_swaps "${seconds}" 1000.0
    call_part observe_watch
    expect_equal "${seconds}" "${wanted[${seconds}]}" "${OBSERVED[fresh]}"
  done

  # When/Then - there was none
  set_swaps
  call_part observe_watch
  expect_equal "no swap" "no" "${OBSERVED[fresh]}"

  return 0
}

# Tests reading the notes.
test_read_watch() {
  describe "read_watch"
  test_case "sees nothing without notes"

  # When/Then - there's no file, and a run before had some
  typeset -ga SWAP_NUMBERS=(7) SWAP_TIMES=(1.5)
  call_part read_watch
  expect_equal "numbers" "" "${SWAP_NUMBERS[*]}"
  expect_equal "times" "" "${SWAP_TIMES[*]}"
  expect_equal "mark" "not seen" "${OBSERVED[mark]}"

  test_case "takes each new number for a replacement, and no other line"

  # Given - the module from before, two replacements, and a mark between
  typeset -g BEFORE_NUMBER=100
  print -rl -- "10.5 100 no" "11.5 200 no" "12.5 200 yes" "13.5 300 yes" \
    "14.5 300 no" > "${WATCH_FILE}"

  # When/Then - only those two count
  call_part read_watch
  expect_equal "two numbers" "200 300" "${SWAP_NUMBERS[*]}"
  expect_equal "two times" "11.5 13.5" "${SWAP_TIMES[*]}"
  expect_equal "seen mark" "seen" "${OBSERVED[mark]}"

  test_case "counts a module that went back to its old file"

  # When/Then - its number is the one from before
  print -rl -- "10.5 100 no" "11.5 200 no" "12.5 100 no" > "${WATCH_FILE}"
  call_part read_watch
  expect_equal "back again" "200 100" "${SWAP_NUMBERS[*]}"

  return 0
}

# Tests notes a restart cut short.
test_read_watch_broken() {
  describe "read_watch, with broken notes"
  test_case "skips each line that isn't whole"

  # Given - good lines around broken ones, the last without an end
  typeset -g BEFORE_NUMBER=100
  print -rl -- "10.5 100 no" "" "11 200 yes" "11.5 2x0 yes" "11.5 200" \
    "11.5 200 ye" "11.5 200 yes more" "x 200 yes" "12.5 300 no" \
    > "${WATCH_FILE}"
  print -rn -- "13.5 40" >> "${WATCH_FILE}"

  # When - reading them
  call_part read_watch

  # Then - only the good ones count, and no broken one shows a mark
  expect_equal "numbers" "300" "${SWAP_NUMBERS[*]}"
  expect_equal "times" "12.5" "${SWAP_TIMES[*]}"
  expect_equal "mark" "not seen" "${OBSERVED[mark]}"

  return 0
}

# Tests how often the module was replaced, and when the old one came back.
test_restored() {
  local seconds
  local -A wanted=(
    0.5 "before the timeout" 178.5 "before the timeout"
    179.0 "at the timeout" 180.0 "at the timeout" 200.0 "at the timeout"
  )

  describe "observe_watch, on the replacements"
  test_case "says nothing went back after one, or none"

  # When/Then - none, then one
  set_swaps
  call_part observe_watch
  expect_equal "none's count" "0" "${OBSERVED[replaced]}"
  expect_equal "none" "no" "${OBSERVED[restored]}"
  set_swaps 10.0
  call_part observe_watch
  expect_equal "one's count" "1" "${OBSERVED[replaced]}"
  expect_equal "one" "no" "${OBSERVED[restored]}"

  test_case "tells a wait that ran out from one that was cut short"

  for seconds in "${(@k)wanted}"; do
    # When/Then - the old module came back that long after the swap
    set_swaps 10.0 "$((10.0 + seconds))"
    call_part observe_watch
    expect_equal "${seconds}'s count" "2" "${OBSERVED[replaced]}"
    expect_equal "${seconds}" "${wanted[${seconds}]}" "${OBSERVED[restored]}"
  done

  test_case "notes how long it was"

  # When/Then - a third replacement changes nothing about it
  set_swaps 10.0 52.0 90.0
  call_part observe_watch
  expect_equal "detail" "42 seconds after the swap" "${DETAILS[restored]}"
  expect_equal "three's count" "3" "${OBSERVED[replaced]}"

  return 0
}

run_module_tests "real tests' view of the watcher's notes" \
  test_file_number \
  test_fresh \
  test_read_watch \
  test_read_watch_broken \
  test_restored
exit "$?"
