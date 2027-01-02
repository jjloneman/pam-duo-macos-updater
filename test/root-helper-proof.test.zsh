#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the root-owned helper keeps a new module only once it's proven, and
# otherwise puts back the last one that was.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# Leaves the sandbox as an install that never finished would.
leave_unfinished_install() {
  print -r -- "unproven" > "${PAM_MODULE_PATH}"
  print -r -- "old" > "${PAM_MODULE_PATH}.previous"
  print -r -- "run.0" > "${SWAPPED_FLAG}"

  return 0
}

# Tests that a restore is on disk before the next install changes the backup.
test_flushed_restore() {
  describe "pam-duo-macos-updater-root, after restoring an earlier install"
  test_case "flushes that before it overwrites the backup"

  # Given - a power loss as it keeps the module, which a kill stands in for
  prepare_install
  leave_unfinished_install
  set_faults "cp 2 signal KILL"

  # When - installing
  install_new_module

  # Then - the restore was flushed by then
  expect_outcome 137 old old none
  expect_equal "flushes" "1" "$(grep -c '' "${SANDBOX}/calls-sync")"

  return 0
}

# Tests a proof that arrives, and one that doesn't.
test_proof() {
  describe "pam-duo-macos-updater-root, waiting for the proof"
  test_case "keeps the new module once it's proven"

  # Given - an approval during the first second
  prepare_install
  set_faults "sleep 1 touch ${CONFIRMED_FLAG}"

  # When - installing
  install_new_module

  # Then - the new module stays, with the old one kept beside it
  expect_outcome 0 new old none
  expect_no_leftovers
  expect_equal "output" "proven after 1s" "${HELPER_OUTPUT}"

  test_case "puts the old module back when no proof arrives"

  # Given - no approval
  prepare_install

  # When - installing
  install_new_module

  # Then - it waits its full time, then restores
  expect_outcome 3 old old none
  expect_no_leftovers
  expect_equal "output" "restored the previous module" "${HELPER_OUTPUT}"
  expect_equal "waits" $'1\n1\n1' "$(read_or_none "${SANDBOX}/calls-sleep")"

  return 0
}

# Tests a Mac that restarts while an install waits for its proof.
test_restart() {
  describe "pam-duo-macos-updater-root, after a restart during the proof"
  test_case "still restores the proven module, and keeps it as the backup"

  # Given - an install killed as it waits
  prepare_install
  set_faults "sleep 1 signal KILL"
  install_new_module
  expect_outcome 137 new old run.1

  # And - a restart, then another module
  empty_run_folder
  set_faults
  print -r -- "newer" > "${SANDBOX}/new.so"

  # When - installing that one, with no approval
  install_new_module

  # Then - the unproven module is gone from both places
  expect_outcome 3 old old none
  expect_no_leftovers
  expect_contains "output" "an earlier install didn't finish; restoring first" \
    "${HELPER_OUTPUT}"

  return 0
}

# Tests a restore that fails.
test_restore_failures() {
  local restore_fault

  describe "pam-duo-macos-updater-root, when the restore fails"
  test_case "says so, and keeps the marker for the daily check"

  for restore_fault in "cp 2 fail" "mv 2 fail"; do
    # Given - no approval, and a step of the restore that fails
    prepare_install
    set_faults "${restore_fault}"

    # When - installing
    install_new_module

    # Then - the unproven module is live, and nothing claims otherwise
    expect_outcome 5 new old run.1
    expect_contains "${restore_fault}" "RESTORE FAILED: test sudo" \
      "${HELPER_OUTPUT}"
    expect_missing "${restore_fault}, claim" "restored the previous" \
      "${HELPER_OUTPUT}"
  done

  return 0
}

# Tests a run ID that can't be written, so the proof could never start.
test_run_id() {
  describe "pam-duo-macos-updater-root, when it can't write its run ID"
  test_case "restores at once rather than waiting"

  # Given - a marker that can't be written once the module is swapped
  prepare_install
  set_faults "mv 1 lock ${SWAPPED_FLAG}"

  # When - installing
  install_new_module

  # Then - the old module is back, with no wait
  expect_outcome 3 old old none
  expect_no_leftovers
  expect_contains "reason" "couldn't record the run ID; restoring" \
    "${HELPER_OUTPUT}"
  expect_equal "waits" "none" "$(read_or_none "${SANDBOX}/calls-sleep")"

  return 0
}

# Tests the restore a run ID that can't be written starts.
test_run_id_restore() {
  describe "pam-duo-macos-updater-root, restoring without a run ID"
  test_case "says when that restore fails too"

  # Given - a marker that can't be written, and a copy back that fails
  prepare_install
  set_faults "mv 1 lock ${SWAPPED_FLAG}" "cp 2 fail"

  # When/Then - the marker is kept
  install_new_module
  expect_outcome 5 new old pending
  expect_contains "reason" "RESTORE FAILED" "${HELPER_OUTPUT}"

  test_case "isn't interrupted by a signal during that restore"

  # Given - the same marker, and a signal once the old module is copied back
  prepare_install
  set_faults "mv 1 lock ${SWAPPED_FLAG}" "cp 2 signal TERM"

  # When/Then - it's as if the signal never came
  install_new_module
  expect_outcome 3 old old none
  expect_no_leftovers

  return 0
}

# Tests an approval left from an earlier run.
test_stale_approval() {
  describe "pam-duo-macos-updater-root, after an earlier approval"
  test_case "never takes an earlier approval as the proof"

  # Given - one left from a run that timed out
  prepare_install
  : > "${CONFIRMED_FLAG}"

  # When/Then - it doesn't count
  install_new_module
  expect_outcome 3 old old none
  expect_no_leftovers

  return 0
}

# Tests what an install that never finished left behind.
test_unfinished_install() {
  describe "pam-duo-macos-updater-root, after an install that never finished"
  test_case "restores first, so the module it keeps is the proven one"

  # Given - an unproven module left live, and an approval for the new one
  prepare_install
  leave_unfinished_install
  set_faults "sleep 1 touch ${CONFIRMED_FLAG}"

  # When - installing
  install_new_module

  # Then - the new module is in, and the proven one is kept
  expect_outcome 0 new old none
  expect_no_leftovers
  expect_contains "output" "an earlier install didn't finish; restoring first" \
    "${HELPER_OUTPUT}"

  test_case "falls back to the proven module, not the unproven one"

  # Given - the same, with no approval
  prepare_install
  leave_unfinished_install

  # When/Then - the proven one is live again
  install_new_module
  expect_outcome 3 old old none

  return 0
}

# Tests one whose old module can't be put back.
test_unfinished_restore() {
  describe "pam-duo-macos-updater-root, when it can't restore first"
  test_case "installs nothing when that first restore fails"

  # Given - a copy back that fails
  prepare_install
  leave_unfinished_install
  set_faults "cp 1 fail"

  # When/Then - it stops there, with the marker kept
  install_new_module
  expect_outcome 5 unproven old run.0
  expect_contains "reason" "RESTORE FAILED" "${HELPER_OUTPUT}"
  expect_equal "staging" "none" "$(read_or_none "${SANDBOX}/calls-install")"

  return 0
}

run_module_tests "root helper proof" \
  test_flushed_restore \
  test_proof \
  test_restart \
  test_restore_failures \
  test_run_id \
  test_run_id_restore \
  test_stale_approval \
  test_unfinished_install \
  test_unfinished_restore
exit "$?"
