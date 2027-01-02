#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the list of expected results is whole, and how a result is judged.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# Forgets what a test expected of its made-up case.
forget_imaginary_case() {
  local key

  for key in "${(@k)EXPECTED}"; do
    if [[ ${key} == imaginary/* ]]; then
      unset "EXPECTED[${key}]"
    fi
  done

  return 0
}

# Tests that each case offered can be explained and judged.
test_cases_covered() {
  local case_name expected_keys=" ${(k)EXPECTED} "

  describe "CASE_NAMES"
  test_case "each have a summary, steps and expected results"

  for case_name in "${CASE_NAMES[@]}" after-restart; do
    # When/Then - it has a summary, and steps
    expect_contains "${case_name}'s summary" " " \
      "${CASE_SUMMARIES[${case_name}]:-}"
    call_part print_steps "${case_name}"
    expect_equal "${case_name}'s steps" "0" "${CALL_STATUS}"
    expect_contains "${case_name}'s steps' text" "  " "${CALL_OUTPUT}"

    # And - it expects something, unless it's only finished afterwards
    if [[ ${case_name} == restart ]]; then
      expect_missing "${case_name}" " ${case_name}/" "${expected_keys}"
    else
      expect_contains "${case_name}" " ${case_name}/" "${expected_keys}"
    fi
  done

  test_case "are the only ones with steps"

  # When/Then - a case nobody wrote is refused
  call_part print_steps imaginary
  expect_equal "status" "1" "${CALL_STATUS}"

  return 0
}

# Tests setting and finding one expected result.
test_expect_result() {
  describe "expect_result and find_expected"
  test_case "print nothing for a check that isn't made"

  # When/Then - there's no such key
  call_part find_expected imaginary exit
  expect_equal "missing status" "0" "${CALL_STATUS}"
  expect_equal "missing" "" "${CALL_OUTPUT}"

  test_case "give back what was set, for that case and check alone"

  # Given - one result
  call_part expect_result imaginary exit "2 to 4"
  expect_equal "setting it" "0" "${CALL_STATUS}"

  # When/Then - only it changed
  call_part find_expected imaginary exit
  expect_equal "found" "2 to 4" "${CALL_OUTPUT}"
  call_part find_expected imaginary helper
  expect_equal "another check" "" "${CALL_OUTPUT}"
  call_part find_expected approve exit
  expect_equal "another case" "0" "${CALL_OUTPUT}"

  # Cleanup
  forget_imaginary_case

  return 0
}

# Tests that the list names nothing nobody would look at.
test_expected_keys() {
  local check key
  local -a unknown=() unlabeled=()

  describe "EXPECTED"
  test_case "names only known cases and checks"

  # When - looking up each key's two halves
  for key in "${(@k)EXPECTED}"; do
    if ((${CASE_NAMES[(Ie)${key%%/*}]} == 0)); then
      if [[ ${key%%/*} != after-restart ]]; then
        unknown+=("${key}")
      fi
    fi

    if ((${CHECK_NAMES[(Ie)${key#*/}]} == 0)); then
      unknown+=("${key}")
    fi
  done

  # Then - each was there
  expect_equal "unknown" "" "${unknown[*]}"

  test_case "has a label for each check"

  # When - looking for each label, those the restart alone uses included
  for check in "${CHECK_NAMES[@]}" state warning; do
    if [[ -z ${CHECK_LABELS[${check}]:-} ]]; then
      unlabeled+=("${check}")
    fi
  done

  # Then - none is missing
  expect_equal "unlabeled" "" "${unlabeled[*]}"

  return 0
}

# Tests one observation against one expectation.
test_is_expected() {
  local pair
  local -A statuses=(
    "0|0" 0
    "0|1" 1
    "2 to 4|1" 1
    "2 to 4|2" 0
    "2 to 4|3" 0
    "2 to 4|4" 0
    "2 to 4|5" 1
    "2 to 4|" 1
    "2 to 4|-3" 1
    "2 to 4|0003" 1
    "2 to 4|1+2" 1
    "2 to 4|18446744073709551619" 1
    "2 to 4|3 or so" 1
    "2 to 4|not seen" 1
    "new|new module" 1
    "new module with the mark or old module|module" 1
    "new module with the mark or old module|new module with the mark" 0
    "new module with the mark or old module|old module" 0
    "new module with the mark or old module|mark" 1
    "none|" 1
    "not seen|not seen" 0
  )

  describe "is_expected"
  test_case "takes a word, either of two, or a number in a range"

  # When/Then - judging each pair
  for pair in "${(@k)statuses}"; do
    call_part is_expected "${pair%%|*}" "${pair#*|}"
    expect_equal "${pair}" "${statuses[${pair}]}" "${CALL_STATUS}"
  done

  return 0
}

# Tests an observation that would do harm if it reached arithmetic.
test_is_expected_arithmetic() {
  describe "is_expected, with a command in a number's place"
  test_case "never runs an observation as arithmetic"

  # When - one holds a command, in a name that exists
  call_part is_expected "2 to 4" 'CHECK_COUNT[$(: > "${SANDBOX}/ran")1]'

  # Then - it's refused, and never ran
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "what ran" "" "$(print -r -- "${SANDBOX}"/ran(N))"

  return 0
}

# Tests judging several checks at once.
test_judge() {
  local check

  describe "judge"
  test_case "records every check with an expectation, past a mismatch"

  # Given - a mismatch, a check never seen, and one nobody expects
  for check in exit helper log mark; do
    expect_result imaginary "${check}" "wanted ${check}"
  done

  typeset -gA OBSERVED=(
    exit "wanted exit" helper "other" log "wanted log" module "new"
  )
  typeset -gA DETAILS=(log "after 12 seconds")

  # When - judging them
  call_part judge imaginary exit helper module mark log

  # Then - it fails, with a row for each but the module
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "rows" \
    "| Tool's exit status | wanted exit | wanted exit | match |  |
| Helper's exit status | wanted helper | other | **MISMATCH** |  |
| Mark of an unfinished install | wanted mark | not seen | **MISMATCH** |  |
| End of the build log | wanted log | wanted log | match | after 12 seconds |" \
    "$(read_if_present "${RECORD_FILE}")"

  test_case "succeeds when all that's expected was seen"

  # When/Then - judging only those, and one nobody expects
  call_part judge imaginary exit module log
  expect_equal "status" "0" "${CALL_STATUS}"

  # Cleanup
  forget_imaginary_case

  return 0
}

run_module_tests "real tests' expectations" \
  test_cases_covered \
  test_expect_result \
  test_expected_keys \
  test_is_expected \
  test_is_expected_arithmetic \
  test_judge
exit "$?"
