#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the real-test script carries its restart case across a restart, which
# is played by ending what the test started and changing the boot's ID.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_helpers.zsh"
source "${0:A:h}/real_tests_stand_in_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# The script's own process, and what it had started, as the second push waited.
typeset -ga RUN_PIDS=()

# Gives the sandbox what a restart does: a new boot ID, and an empty /var/run.
#
# - A script that was killed left its scratch folder, which macOS clears.
finish_played_restart() {
  empty_run_folder
  print -r -- "BBBB-2222" > "${SANDBOX}/boot-session"
  rm -rf -- "${SANDBOX:?}"/temporary/*(N)

  return 0
}

# Takes the Mac down at once while the second push waits, and brings it back.
play_sudden_restart() {
  make_script_copy
  start_restart_case
  kill -KILL "${RUN_PIDS[@]}" 2> /dev/null
  expect_ended "${RUN_PIDS[@]}"
  finish_played_restart
  expect_script_status 137

  return 0
}

# Lets the old module come back while the script waits, as a shutdown that asks
# the helper to end before the script does.
restore_before_script_ends() {
  local helper_pid sudo_pid

  helper_pid="$(read_if_present "${SANDBOX}/helper-pid")"
  kill -TERM "${helper_pid}"
  expect_ended "${helper_pid}"

  # The sudo that waits for the second push is the tool's only other child.
  for sudo_pid in "${(@)RUN_PIDS:#${helper_pid}}"; do
    if [[ "$(ps -o command= -p "${sudo_pid}")" == *"/sudo -A "* ]]; then
      kill -TERM "${sudo_pid}"
    fi
  done

  await_text "press Return to forget this case."

  return 0
}

# Starts the restart case, and waits until its second push does.
start_restart_case() {
  local process_list script_pid

  set_pushes approve wait
  start_script restart
  answer_root_shell
  answer_line "did a denied sudo end at a Password: prompt?" y
  answer_line "Press Return to start" ""
  await_second_push
  script_pid="$(read_if_present "${SANDBOX}/script-pid")"
  process_list="$(list_descendants "${script_pid}")"
  typeset -ga RUN_PIDS=("${script_pid}" ${(f)process_list})

  return 0
}

# Tests an install that ends with no restart.
test_no_restart() {
  describe "restart without a restart"
  test_case "says that nothing was tested, and forgets the case"

  # Given - an install that ended by itself
  make_script_copy
  start_restart_case
  restore_before_script_ends

  # When - pressing Return, as the Mac isn't restarting
  zpty -w -n real_tests $'\n'

  # Then - the run stopped, and no notes are left
  expect_script_status 1
  expect_contains "record" "
## restart

Not tested: the install ended before a restart." "$(read_record)"
  expect_contains "message" "restart didn't go as expected, so this stopped" \
    "${TERMINAL_TEXT}"
  expect_equal "notes" "none" \
    "$(read_or_none "${RECORDS_DIR}/restart-pending")"
  expect_ended "${RUN_PIDS[@]}"

  return 0
}

# Tests the refusals of `after-restart`.
test_refusals() {
  local notes_file

  describe "after-restart"
  test_case "refuses when there's nothing to finish"

  # Given - no notes
  make_script_copy
  notes_file="${RECORDS_DIR}/restart-pending"

  # When - finishing a case that never started
  start_script after-restart

  # Then - it says so
  expect_refusal "there's no restart case to finish"

  test_case "offers to forget notes it can't read"

  # Given - notes that aren't the lines they should be
  print -r -- "garbage" > "${notes_file}"

  # When - keeping them, then forgetting them
  start_script after-restart
  answer_line "Forget the unfinished restart case?" n
  expect_refusal "The notes from before the restart can't be read."
  expect_equal "notes kept" "garbage" "$(read_or_none "${notes_file}")"
  start_script after-restart
  answer_line "Forget the unfinished restart case?" y

  # Then - only the second answer removed them
  expect_refusal "The notes from before the restart can't be read."
  expect_equal "notes" "none" "$(read_or_none "${notes_file}")"

  return 0
}

# Tests a restart that left the new module in place, never proven.
test_restart_kept_new() {
  describe "restart during the proof"
  test_case "finds the new module with its mark, and finishes the install"

  # Given - a Mac that went down at once while the second push waited
  play_sudden_restart

  # When - finishing the case, with both pushes approved
  set_pushes approve approve
  start_script after-restart
  answer_root_shell
  answer_line "Press Return to start" ""
  answer_after_install 2

  # Then - what the restart left is recorded, and so is the install after it
  expect_script_status 0
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row "after the restart" "After the restart" "new module with the mark"
  expect_row "after the restart" "status warns about it" yes
  expect_row after-restart "Earlier install finished first" yes
  expect_row after-restart "End of the build log" proven
  expect_row after-restart "Left behind" none
  expect_row after-restart "Pushes from the install" 2
  expect_contains "end" "The restart case matched." "${TERMINAL_TEXT}"
  expect_equal "notes" "none" \
    "$(read_or_none "${RECORDS_DIR}/restart-pending")"
  expect_equal "records" 1 "$(print -rl -- "${RECORDS_DIR}"/*.md | grep -c '')"

  return 0
}

# Tests a restart whose shutdown let the helper put the old module back.
test_restart_restored_old() {
  describe "restart after a restore"
  test_case "keeps its notes when the script is ended too"

  # Given - a shutdown that ended the helper first
  make_script_copy
  start_restart_case
  restore_before_script_ends

  # When - it ends the script as well
  kill -TERM "${RUN_PIDS[1]}"

  # Then - the notes are still there
  expect_script_status 143
  expect_contains "notes" "AAAA-1111" \
    "$(read_or_none "${RECORDS_DIR}/restart-pending")"
  expect_ended "${RUN_PIDS[@]}"

  test_case "finds the old module without the mark, and installs again"

  # Given - the Mac back up
  finish_played_restart
  set_pushes approve approve

  # When - finishing the case
  start_script after-restart
  answer_root_shell
  answer_line "Press Return to start" ""
  answer_after_install 2

  # Then - both halves are recorded, with no earlier install to finish
  expect_script_status 0
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row "after the restart" "After the restart" \
    "old module without the mark"
  expect_row "after the restart" "status warns about it" no
  expect_row after-restart "Earlier install finished first" no

  return 0
}

# Tests an install after the restart that never got to its swap.
test_restart_retry() {
  describe "after-restart, when its install fails"
  test_case "can run again, and still knows what the restart left"

  # Given - a first push that was denied, with the mark still there
  play_sudden_restart
  set_pushes deny approve
  start_script after-restart
  answer_root_shell
  answer_line "Press Return to start" ""
  answer_after_install 1
  answer_line "Keep this case, so you can run after-restart again?" y
  expect_script_status 1
  expect_missing "a wait for no helper" "Waiting for" "${TERMINAL_TEXT}"

  # When - running it again, with both approved
  set_pushes approve approve
  start_script after-restart
  answer_root_shell
  answer_line "Press Return to start" ""
  answer_after_install 2

  # Then - it all matched this time, and the notes are gone
  expect_script_status 0
  expect_contains "advice" "skip its item 3" "${TERMINAL_TEXT}"
  expect_contains "verdict" "judged the restart: match." \
    "${TERMINAL_TEXT}"
  expect_row "after the restart" "After the restart" "new module with the mark"
  expect_contains "end" "The restart case matched." "${TERMINAL_TEXT}"
  expect_equal "notes" "none" \
    "$(read_or_none "${RECORDS_DIR}/restart-pending")"

  return 0
}

# Tests finishing the case on a Mac that never went down.
test_same_boot() {
  describe "after-restart on the same boot"
  test_case "refuses, and offers to forget the case"

  # Given - a restart case cut short, and no restart
  make_script_copy
  start_restart_case
  restore_before_script_ends
  kill -TERM "${RUN_PIDS[1]}"
  expect_script_status 143
  rm -f -- "${SANDBOX}/sudo-calls"

  # When - finishing it anyway, and forgetting it
  start_script after-restart
  answer_line "Forget the unfinished restart case?" y

  # Then - it installed nothing, and the notes are gone
  expect_refusal "The Mac hasn't restarted since the restart case began."
  expect_equal "notes" "none" \
    "$(read_or_none "${RECORDS_DIR}/restart-pending")"

  return 0
}

run_module_tests "real-test restart" \
  test_no_restart \
  test_refusals \
  test_restart_kept_new \
  test_restart_restored_old \
  test_restart_retry \
  test_same_boot
exit "$?"
