#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the questions only take the answers they offer, and that nobody there
# to answer ends the script.
#
# - Whether the script can be answered on a real terminal is for
#   test/real-tests-cases.test.zsh.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# Asks a question once everything `type_early` types is waiting to be read.
ask_after_typing() {
  if ! wait_until test -e "${SANDBOX}/typed"; then
    return 1
  fi

  ask_choice "$@"

  return "$?"
}

# Succeeds once the question has been printed this many times.
#
# - `call` sends what's printed to a file, which is how the typing waits for it.
has_asked() {
  local printed
  local -a parts

  printed="$(read_if_present "${SANDBOX}/call-output")"
  parts=("${(@s:Which? [:)printed}")

  [[ ${#parts} -gt ${1} ]]

  return "$?"
}

# Tests a question with a list of answers.
test_ask_choice() {
  local asked_again="Which? [y/n/stop] Please type one of: y, n, stop"

  describe "ask_choice"
  test_case "asks until it gets one of the answers"

  # When - typing wrong ones first: none, too much, another case and a pattern
  call_part ask_choice "Which?" y n stop \
    < <(type_answers "" "y n" Y "*" stop)

  # Then - it took the last, having asked five times
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "answer" "stop" "${ANSWER}"
  expect_equal "output" "${asked_again}
${asked_again}
${asked_again}
${asked_again}
Which? [y/n/stop] " "${CALL_OUTPUT}"

  test_case "drops what was typed before it asked"

  # When - a y was typed too early, twice
  call_part ask_after_typing "Which?" y n < <(type_early y n)

  # Then - only the answer typed after the question counts
  expect_equal "answer" "n" "${ANSWER}"

  return 0
}

# Tests a question with two answers.
test_ask_yes() {
  describe "ask_yes"
  test_case "succeeds on a yes, and fails on a no"

  # When/Then - each answer
  call_part ask_yes "Which?" < <(type_answers y)
  expect_equal "yes" "0" "${CALL_STATUS}"
  call_part ask_yes "Which?" < <(type_answers n)
  expect_equal "no" "1" "${CALL_STATUS}"

  return 0
}

# Tests that a question nobody can answer ends the script.
test_end_of_input() {
  local question

  describe "read_answer, with nobody there"

  for question in ask_choice ask_yes pause; do
    test_case "ends the script from ${question}"

    # When - its input has ended
    call_part in_subshell "${question}" "Which?" y n < /dev/null

    # Then - it stops, rather than asking forever
    expect_equal "status" "1" "${CALL_STATUS}"
    expect_contains "message" "no answer came, so this stopped" \
      "${CALL_OUTPUT}"
  done

  test_case "ends the script when the person leaves halfway"

  # When - a wrong answer is the last thing typed
  call_part in_subshell ask_choice "Which?" y n < <(type_answers maybe)

  # Then - it stops too
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "no answer came, so this stopped" "${CALL_OUTPUT}"

  return 0
}

# Tests waiting for Return.
test_pause() {
  describe "pause"
  test_case "goes on after a line, whatever it holds"

  # When/Then - only Return, then a word
  call_part pause "Which? [" < <(type_answers "")
  expect_equal "Return" "0" "${CALL_STATUS}"
  call_part pause "Which? [" < <(type_answers "what")
  expect_equal "a word" "0" "${CALL_STATUS}"

  return 0
}

# Types each answer once the question for it is there, then leaves.
type_answers() {
  local typed
  local -i asked=0

  for typed in "$@"; do
    asked=$((asked + 1))

    if ! wait_until has_asked "${asked}"; then
      return 1
    fi

    print -r -- "${typed}"
  done

  return 0
}

# Types an answer twice before the question is there, and another after it.
type_early() {
  print -rl -- "${1}" "${1}"
  : > "${SANDBOX}/typed"
  type_answers "${2}"

  return "$?"
}

run_module_tests "real tests' questions" \
  test_ask_choice \
  test_ask_yes \
  test_end_of_input \
  test_pause
exit "$?"
