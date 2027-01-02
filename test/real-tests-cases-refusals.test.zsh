#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the real-test script refuses to start from a state whose result
# couldn't be trusted or undone, before it asks sudo for anything.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_helpers.zsh"
source "${0:A:h}/real_tests_stand_in_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# Runs until the sandbox's ready file is gone, holding the lock it's given, if
# any. What follows that on its command line is there for `ps` to show.
typeset -gr WAITING_PROCESS='
  zmodload zsh/system zsh/zselect

  if [[ -n ${2} ]]; then
    zsystem flock -f lock_descriptor "${2}"
  fi

  : > "${1}"

  while [[ -e ${1} ]]; do
    zselect -t 10
  done
'

# The process start_waiting_process started.
typeset -g WAITING_PID=""

# Starts a harmless process, and waits until it's ready.
#
# - It takes the lock to hold, or nothing, then what else to show in `ps`.
start_waiting_process() {
  /bin/zsh -fc "${WAITING_PROCESS}" waiting "${SANDBOX}/ready" "$@" \
    > /dev/null 2>&1 < /dev/null &
  typeset -g WAITING_PID="${!}"

  while [[ ! -e ${SANDBOX}/ready ]]; do
    command sleep 0.05
  done

  return 0
}

# Ends that process, by its ID.
stop_waiting_process() {
  kill "${WAITING_PID}"
  wait "${WAITING_PID}" 2> /dev/null

  return 0
}

# Tests what it says when called wrongly, or only for help.
test_arguments() {
  local case_name

  describe "the arguments"
  test_case "lists every case for --help"

  # Given - a sandbox copy
  make_script_copy

  # When - asking for help, with no terminal
  run_without_terminal --help

  # Then - each case is there
  expect_equal "status" 0 "${CALL_STATUS}"

  for case_name in cached-ticket build approve deny no-ticket \
    interrupt-before interrupt-restore close restart after-restart; do
    expect_contains "${case_name}" "  ${case_name} " "${CALL_OUTPUT}"
  done

  test_case "refuses an unknown case, even after a known one"

  # When - one of the names is wrong
  run_without_terminal build aprove

  # Then - nothing runs
  expect_equal "status" 2 "${CALL_STATUS}"
  expect_contains "message" "unknown case: aprove" "${CALL_OUTPUT}"
  expect_missing "case" "=== build" "${CALL_OUTPUT}"

  return 0
}

# Tests a helper that's gone, changed or still working.
test_helper() {
  describe "the helper"
  test_case "refuses while an earlier install's helper is running"

  # Given - a process that looks like it in `ps`
  make_script_copy
  start_waiting_process "" "${HELPER_PATH}" module

  # When - starting a case, which has to look for it
  start_script approve

  # Then - it refuses
  expect_refusal "an earlier install is still waiting"
  stop_waiting_process

  test_case "refuses a helper that differs from the repo's"

  # Given - one more line in the installed one
  print -r -- "# changed" >> "${HELPER_PATH}"

  # When - starting a case
  start_script approve

  # Then - it refuses
  expect_refusal "${HELPER_PATH} differs from the repo"

  test_case "refuses when the helper is missing"

  # Given - no helper
  rm -f -- "${HELPER_PATH}"

  # When - starting a case
  start_script approve

  # Then - it refuses
  expect_refusal "${HELPER_PATH} is missing"

  return 0
}

# Tests what an install that never finished can leave.
test_leftovers() {
  local leftover leftover_path
  local -A leftover_paths

  describe "what an install left behind"
  make_script_copy
  leftover_paths=(
    "mark" "${SWAPPED_FLAG}"
    "proof" "${CONFIRMED_FLAG}"
    "staged module" "${PAM_MODULE_PATH}.new"
  )

  for leftover in "${(@k)leftover_paths}"; do
    leftover_path="${leftover_paths[${leftover}]}"

    test_case "refuses a leftover ${leftover}"

    # Given - only that file
    : > "${leftover_path}"

    # When - starting even the case that installs nothing
    start_script build

    # Then - it names what's there, and leaves it alone
    expect_refusal "an earlier install left something behind (${leftover})"
    expect_equal "file" "" "$(read_or_none "${leftover_path}")"

    # Cleanup
    rm -f -- "${leftover_path}"
  done

  return 0
}

# Tests that two copies can't watch one module.
test_lock() {
  local lock_file
  local -i lock_status

  describe "the lock"
  test_case "is held for as long as the script runs"

  # Given - a script waiting at its first question
  make_script_copy
  lock_file="${RECORDS_DIR}/lock"
  start_script approve
  await_text "Is a root shell open"

  # When - taking the lock from another process
  /bin/zsh -fc 'zmodload zsh/system; zsystem flock -t 1 "${1}"' taker \
    "${lock_file}" 2> /dev/null
  lock_status="$?"

  # Then - it's taken, which zsystem reports as 2
  expect_equal "lock" 2 "${lock_status}"
  zpty -w -n real_tests $'n\n'
  expect_refusal "open one first"

  test_case "keeps a second copy from starting"

  # Given - another process that holds it
  start_waiting_process "${lock_file}"

  # When - starting a case
  start_script approve

  # Then - it refuses
  expect_refusal "another copy of this script is running"
  stop_waiting_process

  return 0
}

# Tests that a person has to be there.
test_terminal() {
  describe "the terminal"
  test_case "has to be there"

  # Given - a sandbox ready for an install
  make_script_copy

  # When - nobody is there to answer
  run_without_terminal approve

  # Then - it stops before its first question
  expect_equal "status" 1 "${CALL_STATUS}"
  expect_contains "message" "need a person at a terminal" "${CALL_OUTPUT}"
  expect_missing "question" "Is a root shell open" "${CALL_OUTPUT}"
  expect_equal "sudo calls" "none" "$(read_or_none "${SANDBOX}/sudo-calls")"

  return 0
}

# Tests that there has to be a way back before anything starts.
test_ways_back() {
  describe "the ways back"
  test_case "refuses with no root shell open"

  # Given - a sandbox ready for an install
  make_script_copy

  # When - saying that no root shell is open
  start_script approve
  answer_line "Is a root shell open" n

  # Then - it refuses
  expect_refusal "open one first: it's the way back if sudo stops working"

  test_case "refuses with no spare copy of the module"

  # Given - no spare copy
  rm -f -- "${PAM_MODULE_PATH}.before-tests"

  # When - starting a case
  start_script approve

  # Then - it refuses
  expect_refusal "${PAM_MODULE_PATH}.before-tests is missing"

  test_case "refuses while a restart case is unfinished"

  # Given - that case's notes
  print -r -- "AAAA-1111" > "${RECORDS_DIR}/restart-pending"

  # When - starting another case
  start_script build

  # Then - it refuses, and keeps the notes
  expect_refusal "the restart case isn't finished"
  expect_equal "notes" "AAAA-1111" \
    "$(read_or_none "${RECORDS_DIR}/restart-pending")"

  return 0
}

run_module_tests "real-test refusals" \
  test_arguments \
  test_helper \
  test_leftovers \
  test_lock \
  test_terminal \
  test_ways_back
exit "$?"
