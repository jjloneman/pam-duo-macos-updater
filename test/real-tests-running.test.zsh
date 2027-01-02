#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves that running the tool keeps what it said and how it ended, and that
# nothing is judged while its helper, or the other window's install, goes on.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# What the person answers about the other window's install, in order.
typeset -ga WINDOW_ANSWERS=()

# Stands in for the person, with the next of WINDOW_ANSWERS.
ask_yes() {
  local answer="${WINDOW_ANSWERS[1]:-y}"

  record_call ask_yes
  typeset -ga WINDOW_ANSWERS=("${(@)WINDOW_ANSWERS[2,-1]}")

  [[ ${answer} == y ]]

  return "$?"
}

# Stands in for `readiness`, with a helper that runs while its file is there.
is_helper_running() {
  [[ -e ${SANDBOX}/helper-running ]]

  return "$?"
}

# Writes the tool: it prints on both streams, and ends with a status.
make_tool() {
  print -rl -- '#!/bin/sh' 'echo "ran $*"' 'echo "an error" >&2' "exit ${1}" \
    > "${TOOL_PATH}"
  chmod 755 "${TOOL_PATH}"

  return "$?"
}

# Stands in for Return, by when the other window's install may have swapped.
pause() {
  record_call pause

  if [[ -e ${SANDBOX}/swap-at-return ]]; then
    print -r -- "11.5 200 yes" >> "${WATCH_FILE}"
  fi

  return 0
}

# Removes a file once the script says it's waiting for the helper.
remove_once_waiting() {
  if wait_until said_waiting; then
    rm -f -- "${1}"
  fi

  return 0
}

# Succeeds once the script has said that it's waiting.
said_waiting() {
  [[ $(read_if_present "${SANDBOX}/call-output") == *"Waiting for"* ]]

  return "$?"
}

# Tests running the tool.
test_run_tool() {
  describe "run_tool"
  test_case "keeps the tool's own status and all it printed"

  # Given - what an earlier case left
  print -r -- "5" > "${SCRATCH_DIR}/status"
  print -r -- "earlier" > "${SCRATCH_DIR}/output"
  make_tool 7

  # When - running it
  call_part run_tool rebuild --reinstall

  # Then - its status isn't tee's, and its words are shown and kept
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "tool's status" "7" "${OBSERVED[exit]}"
  expect_equal "shown" "ran rebuild --reinstall
an error" "${CALL_OUTPUT}"
  expect_equal "kept" "${CALL_OUTPUT}" "$(< "${SCRATCH_DIR}/output")"

  # When/Then - it succeeds
  make_tool 0
  call_part run_tool build
  expect_equal "success" "0" "${OBSERVED[exit]}"

  return 0
}

# Tests waiting for the helper.
test_wait_for_helper() {
  local helper_sign="${SANDBOX}/helper-running"

  setopt local_options no_bg_nice
  describe "wait_for_helper"
  test_case "returns at once when nothing is running"

  # When/Then - it has nothing to say
  call_part wait_for_helper
  expect_equal "nothing's status" "0" "${CALL_STATUS}"
  expect_equal "nothing's output" "" "${CALL_OUTPUT}"

  # When/Then - an old mark is there, with no helper left to clear it
  : > "${SWAPPED_FLAG}"
  call_part wait_for_helper
  expect_equal "old mark's output" "" "${CALL_OUTPUT}"

  test_case "waits for the helper to end"

  # Given - a helper, until the script has said it's waiting
  : > "${helper_sign}"
  rm -f -- "${SANDBOX}/call-output"
  remove_once_waiting "${helper_sign}" &

  # When - waiting
  call_part wait_for_helper
  wait "${!}"

  # Then - it returned once that was gone, having said so once
  expect_equal "helper" "" "$(print -r -- "${helper_sign}"(N))"
  expect_equal "helper's output" \
    "Waiting for the helper to end, up to 210 seconds..." "${CALL_OUTPUT}"

  return 0
}

# Tests waiting for the other window to close.
test_wait_for_window() {
  describe "wait_for_window"
  test_case "takes Return at once when the module was replaced"

  # Given - the module from before, and a swap
  typeset -g BEFORE_NUMBER=100
  print -rl -- "10.5 100 no" "11.5 200 yes" > "${WATCH_FILE}"

  # When/Then - it asks nothing more
  call_part wait_for_window
  expect_equal "swapped" "pause" "$(read_calls)"

  test_case "waits again while that install may still come"

  # Given - no swap until the person presses Return again
  print -r -- "10.5 100 no" > "${WATCH_FILE}"
  typeset -ga WINDOW_ANSWERS=(n y)

  # When/Then - a no waits again, and a yes ends it
  call_part wait_for_window
  expect_equal "no, then yes" "pause
pause
ask_yes
pause
ask_yes" "$(read_calls)"

  return 0
}

# Tests a helper that outlasts its own limit.
test_wait_limit() {
  describe "wait_for_helper, when the helper never ends"
  test_case "gives up at its deadline"

  # Given - a helper that never ends, and two seconds in all to wait for it
  : > "${SANDBOX}/helper-running"
  typeset -g CONFIRM_TIMEOUT="$((2 - HELPER_MARGIN_SECONDS))"

  # When/Then - it comes back with the helper still there, having said so once
  call_part wait_for_helper
  expect_equal "deadline's status" "0" "${CALL_STATUS}"
  expect_equal "deadline's output" \
    "Waiting for the helper to end, up to 2 seconds..." "${CALL_OUTPUT}"

  return 0
}

run_module_tests "real tests' runs of the tool" \
  test_run_tool \
  test_wait_for_helper \
  test_wait_for_window \
  test_wait_limit
exit "$?"
