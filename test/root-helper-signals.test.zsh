#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves that a signal at each stage below leaves the last proven module live,
# or a marker saying that an unproven one is.
#
# - Each signal comes from a stand-in tool the helper is waiting for, so it
#   lands at that stage every time.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# Tests a signal before the swap, which nothing traps.
test_before_swap() {
  describe "pam-duo-macos-updater-root, interrupted before the swap"
  test_case "stops with the old module live and no marker"

  # Given - a signal once the new module is staged
  prepare_install
  set_faults "install 1 signal TERM"

  # When/Then - the signal ends it, as 128 + 15. The staged copy is left behind,
  # which issue 28 fixes, so it isn't checked.
  install_new_module
  expect_outcome 143 old none none

  return 0
}

# Tests a signal during either flush to disk, before the new module is live.
test_during_flush() {
  describe "pam-duo-macos-updater-root, interrupted as it flushes to disk"
  test_case "ends with the old module live and no marker"

  # Given - a signal during the first, before the marker
  prepare_install
  set_faults "sync 1 signal TERM"

  # When/Then - the signal ends it, as 128 + 15. The staged copy is left behind,
  # which issue 28 fixes, so it isn't checked.
  install_new_module
  expect_outcome 143 old old none

  # Given - a signal during the second, after the marker
  prepare_install
  set_faults "sync 2 signal TERM"

  # When/Then - it's restored, as after the swap
  install_new_module
  expect_outcome 4 old old none
  expect_no_leftovers

  return 0
}

# Tests a signal that arrives as the module is being put back.
test_during_restore() {
  describe "pam-duo-macos-updater-root, interrupted during a restore"
  test_case "finishes the restore that a timeout started"

  # Given - no approval, and a signal at each step of the restore
  prepare_install
  set_faults "cp 2 signal TERM" "mv 2 signal HUP"

  # When/Then - it's as if neither came
  install_new_module
  expect_outcome 3 old old none
  expect_no_leftovers

  test_case "still restores when another signal follows the first"

  # Given - a closed terminal, then a different signal as it restores
  prepare_install
  set_faults "sleep 1 signal HUP" "cp 2 signal TERM"

  # When/Then - the old module is back
  install_new_module
  expect_outcome 4 old old none
  expect_no_leftovers

  return 0
}

# Tests a signal as the module is swapped.
test_during_swap() {
  describe "pam-duo-macos-updater-root, interrupted during the swap"
  test_case "puts the old module back"

  # Given - a signal as the new module lands
  prepare_install
  set_faults "mv 1 signal TERM"

  # When/Then - it's restored before any wait
  install_new_module
  expect_outcome 4 old old none
  expect_no_leftovers
  expect_equal "waits" "none" "$(read_or_none "${SANDBOX}/calls-sleep")"

  return 0
}

# Tests each signal during the wait for the proof.
test_during_wait() {
  local signal_name

  describe "pam-duo-macos-updater-root, interrupted as it waits"
  test_case "puts the old module back at once"

  for signal_name in HUP INT TERM; do
    # Given - that signal in the first second
    prepare_install
    set_faults "sleep 1 signal ${signal_name}"

    # When/Then - it restores without waiting any longer
    install_new_module
    expect_outcome 4 old old none
    expect_no_leftovers
    expect_equal "waits after ${signal_name}" "1" \
      "$(read_or_none "${SANDBOX}/calls-sleep")"
  done

  test_case "says when it can't, and keeps the marker"

  # Given - a closed terminal, and a copy back that fails
  prepare_install
  set_faults "sleep 1 signal HUP" "cp 2 fail"

  # When/Then - the unproven module is live, and marked
  install_new_module
  expect_outcome 5 new old run.1
  expect_contains "reason" "RESTORE FAILED" "${HELPER_OUTPUT}"

  return 0
}

# Tests a signal once a failed swap has nothing left to restore.
test_failed_swap() {
  describe "pam-duo-macos-updater-root, interrupted after a failed swap"
  test_case "ends at once, as before the swap"

  # Given - a rename that fails, and a signal as the marker is removed
  prepare_install
  set_faults "mv 1 fail" "rm 2 signal TERM"

  # When/Then - the signal ends it, as 128 + 15, with no restore
  install_new_module
  expect_outcome 143 old old none
  expect_missing "restore" "restored the previous" "${HELPER_OUTPUT}"

  return 0
}

# Tests a power loss during either flush to disk, which a kill stands in for.
test_killed_flush() {
  describe "pam-duo-macos-updater-root, killed as it flushes to disk"
  test_case "marks the swap only once the kept module is on disk"

  # Given - a kill during the first flush
  prepare_install
  set_faults "sync 1 signal KILL"

  # When/Then - there's no marker yet to restore an unflushed module by
  install_new_module
  expect_outcome 137 old old none

  test_case "swaps only once the marker is on disk"

  # Given - the same during the second
  prepare_install
  set_faults "sync 2 signal KILL"

  # When/Then - the marker is there, and the old module is still live
  install_new_module
  expect_outcome 137 old old pending

  return 0
}

# Tests signals that nothing traps during the wait.
test_untrapped_signals() {
  describe "pam-duo-macos-updater-root, sent what it doesn't trap"
  test_case "takes no notice of a quit"

  # Given - that signal, which zsh ignores, in the first second
  prepare_install
  set_faults "sleep 1 signal QUIT"

  # When/Then - it waits its full time, then restores
  install_new_module
  expect_outcome 3 old old none
  expect_equal "waits" $'1\n1\n1' "$(read_or_none "${SANDBOX}/calls-sleep")"

  test_case "leaves its marker when it's killed outright"

  # Given - a signal nothing can catch
  prepare_install
  set_faults "sleep 1 signal KILL"

  # When/Then - the marker tells the daily check, and the status is 128 + 9
  install_new_module
  expect_outcome 137 new old run.1

  return 0
}

run_module_tests "root helper signals" \
  test_before_swap \
  test_during_flush \
  test_during_restore \
  test_during_swap \
  test_during_wait \
  test_failed_swap \
  test_killed_flush \
  test_untrapped_signals
exit "$?"
