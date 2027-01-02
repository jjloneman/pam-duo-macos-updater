#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the real-test script outlives what its cases interrupt, records it, and
# leaves no watcher behind however it ends itself.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_helpers.zsh"
source "${0:A:h}/real_tests_stand_in_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# The processes the script had started when the `close` case began to wait.
typeset -ga WATCHER_PIDS=()

# The install that stands in for the one in the person's other window.
typeset -g WINDOW_PID=""

# Starts the `close` case, and waits until it's watching.
start_close_case() {
  local process_list script_pid

  start_script close
  answer_root_shell
  answer_line "Press Return to start" ""
  await_text "Press Return here once you've closed that window."
  script_pid="$(read_if_present "${SANDBOX}/script-pid")"
  process_list="$(list_descendants "${script_pid}")"
  typeset -ga WATCHER_PIDS=(${(f)process_list})

  if ((${#WATCHER_PIDS} == 0)); then
    fail_check "watcher" "nothing was watching"
  fi

  return 0
}

# Starts an install of its own, as the person does in another window.
start_window() {
  /usr/bin/env "HOME=${SANDBOX}/home" /bin/zsh -f \
    "${SANDBOX}/repo/bin/pam-duo-macos-updater" rebuild --reinstall \
    > "${SANDBOX}/window-output" 2>&1 < /dev/null &
  typeset -g WINDOW_PID="${!}"

  return 0
}

# Tests closing the window an install runs in.
test_close() {
  local -a window_processes

  describe "close"
  test_case "records an install whose window closed during the proof"

  # Given - a script that's watching, and an install waiting in another window
  make_script_copy
  set_pushes approve wait
  start_close_case
  start_window
  await_second_push
  window_processes=("${WINDOW_PID}" $(list_descendants "${WINDOW_PID}"))

  # When - the window closes, which hangs up each of its processes once
  # A wait's `sleep` may have ended since, which is no failure.
  kill -HUP "${window_processes[@]}" 2> /dev/null
  expect_ended "${window_processes[@]}"
  zpty -w -n real_tests $'\n'
  answer_after_install 2

  # Then - the old module is back well before the timeout
  expect_script_status 0
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row close "End of the build log" restored
  expect_row close "Module afterwards" old
  expect_row close "Times the module was replaced" 2
  expect_row close "Old module back" "before the timeout"
  expect_row close "Mark of an unfinished install" seen
  expect_row close "Left behind" none

  # And - the watcher has ended with the run
  expect_ended "${WATCHER_PIDS[@]}"

  return 0
}

# Tests Ctrl+C while the first push waits.
test_interrupt_before() {
  describe "interrupt-before"
  test_case "records that Ctrl+C before the swap changed nothing"

  # Given - a first push nobody answers
  make_script_copy
  set_pushes wait approve
  start_script interrupt-before
  answer_root_shell
  answer_line "Press Return to start" ""
  await_file_text "${SANDBOX}/sudo-calls" "sudo -v"

  # When - pressing Ctrl+C
  press_interrupt
  answer_line "Press Return once you've stopped pressing Ctrl+C." ""
  answer_after_install 1

  # Then - the tool was stopped, and the script went on to record it
  expect_script_status 0
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row interrupt-before "Tool's exit status" 130
  expect_row interrupt-before "Module afterwards" untouched
  expect_row interrupt-before "Mark of an unfinished install" "not seen"
  expect_row interrupt-before "Times the module was replaced" 0
  expect_row interrupt-before "sudo works afterwards" yes
  expect_missing "helper" "sudo -n" \
    "$(read_if_present "${SANDBOX}/sudo-calls")"

  return 0
}

# Tests Ctrl+C twice while the second push waits.
test_interrupt_restore() {
  describe "interrupt-restore"
  test_case "records the old module coming back after Ctrl+C"

  # Given - a second push nobody answers
  make_script_copy
  set_pushes approve wait
  start_script interrupt-restore
  answer_root_shell
  answer_line "Press Return to start" ""
  await_second_push

  # When - pressing Ctrl+C, and again once the tool has ended
  press_interrupt
  await_text "Press Return once you've stopped pressing Ctrl+C."
  press_interrupt
  zpty -w -n real_tests $'\n'
  answer_after_install 2

  # Then - the second one ended nothing, and the old module is back
  expect_script_status 0
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row interrupt-restore "Tool's exit status" 130
  expect_row interrupt-restore "End of the build log" restored
  expect_row interrupt-restore "Module afterwards" old
  expect_row interrupt-restore "Times the module was replaced" 2
  expect_row interrupt-restore "Old module back" "before the timeout"
  expect_row interrupt-restore "Left behind" none
  expect_equal "module" "old" "$(read_or_none "${PAM_MODULE_PATH}")"

  return 0
}

# Tests that the watcher never outlives the script.
test_watcher() {
  local signal_name
  local -A exit_statuses=(HUP 129 TERM 143)

  describe "the watcher"

  for signal_name in HUP TERM; do
    test_case "ends when ${signal_name} ends the script"

    # Given - a script that's watching
    make_sandbox
    make_script_copy
    start_close_case

    # When - the signal arrives
    kill "-${signal_name}" "$(read_if_present "${SANDBOX}/script-pid")"

    # Then - both have ended
    expect_script_status "${exit_statuses[${signal_name}]}"
    expect_ended "${WATCHER_PIDS[@]}"
  done

  return 0
}

# Tests the watcher when nothing tells it to stop, or a case doesn't match.
test_watcher_alone() {
  local script_pid

  describe "the watcher by itself"
  test_case "ends when the script is killed"

  # Given - a script that's watching
  make_script_copy
  start_close_case
  script_pid="$(read_if_present "${SANDBOX}/script-pid")"

  # When - it's killed, so it can't clean up
  kill -KILL "${script_pid}"

  # Then - the watcher ends all the same
  expect_ended "${script_pid}" "${WATCHER_PIDS[@]}"
  rm -rf -- "${SANDBOX:?}"/temporary/*(N)
  expect_script_status 137

  test_case "ends before the questions, when a case doesn't match"

  # Given - another script that's watching
  start_close_case

  # When - pressing Return too early, then saying that no install came
  zpty -w -n real_tests $'\n'
  answer_line "Has it ended, or never started?" n
  answer_line "Press Return here once you've closed that window." ""
  answer_line "Has it ended, or never started?" y
  await_text "MISMATCH: Module afterwards"

  # Then - it has ended while the script still waits for an answer
  expect_ended "${WATCHER_PIDS[@]}"
  expect_equal "script's status so far" "" \
    "$(read_if_present "${SANDBOX}/script-status")"
  answer_after_install 0
  expect_script_status 1

  return 0
}

run_module_tests "real-test interrupts" \
  test_close \
  test_interrupt_before \
  test_interrupt_restore \
  test_watcher \
  test_watcher_alone
exit "$?"
