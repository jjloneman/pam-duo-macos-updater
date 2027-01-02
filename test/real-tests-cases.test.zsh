#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the real-test script sees what each case did, against the real install
# code and a sandbox copy of the real helper.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_helpers.zsh"
source "${0:A:h}/real_tests_stand_in_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# Tests an install that's approved twice.
test_approve() {
  describe "approve"
  test_case "records an approved install"

  # Given - both pushes approved, and what an earlier case's watcher saw
  make_script_copy
  print -rl -- "10.5 1 no" "11.5 2 yes" > "${RECORDS_DIR}/watch"

  # When - answering as it asks
  start_script approve
  answer_root_shell
  answer_line "Press Return to start" ""
  answer_after_install 2

  # Then - every check matched
  expect_script_status 0
  expect_contains "end" "Every case that ran matched" "${TERMINAL_TEXT}"
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row approve "Tool's exit status" 0
  expect_row approve "Helper's exit status" 0
  expect_row approve "End of the build log" proven
  expect_row approve "Module afterwards" new
  expect_row approve "Times the module was replaced" 1
  expect_row approve "Mark of an unfinished install" seen
  expect_row approve "Left behind" none
  expect_row approve "Pushes from the install" 2
  expect_row approve "sudo works afterwards" yes

  return 0
}

# Tests a build that installs nothing.
test_build() {
  describe "build"
  test_case "needs no root shell, helper or spare copy"

  # Given - none of what an install needs
  make_script_copy
  rm -f -- "${HELPER_PATH}" "${PAM_MODULE_PATH}.before-tests"

  # When - running only the build
  start_script build
  answer_line "Press Return to start" ""
  answer_line "How many pushes did the install send?" 0

  # Then - it matched, and asked for neither sudo nor a root shell
  expect_script_status 0
  expect_missing "root shell" "root shell" "${TERMINAL_TEXT}"
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row build "Module afterwards" untouched
  expect_row build "Mark of an unfinished install" "not seen"
  expect_row build "Times the module was replaced" 0
  expect_row build "Pushes from the install" 0
  expect_equal "sudo calls" "none" "$(read_or_none "${SANDBOX}/sudo-calls")"

  return 0
}

# Tests an install just after another approval.
test_cached_ticket() {
  describe "cached-ticket"
  test_case "records that the earlier approval was still fresh"

  # Given - both pushes approved
  make_script_copy

  # When - saying that an approval came just before
  start_script cached-ticket
  answer_root_shell
  answer_line "did you approve a push in THIS" y
  answer_line "Press Return to start" ""
  answer_after_install 2

  # Then - the record says so
  expect_script_status 0
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row cached-ticket "An earlier approval was still fresh" yes
  expect_row cached-ticket "Module afterwards" new
  expect_row cached-ticket "Pushes from the install" 2

  test_case "stops when there was no earlier approval"

  # When - saying that none came
  start_script cached-ticket
  answer_root_shell
  answer_line "did you approve a push in THIS" n

  # Then - it says how to get one, and runs nothing
  expect_script_status 1
  expect_contains "advice" 'Run "sudo -v" in this window' "${TERMINAL_TEXT}"
  expect_missing "case" "=== cached-ticket" "${TERMINAL_TEXT}"

  return 0
}

# Tests an install whose second push is denied.
test_deny() {
  describe "deny"
  test_case "records the old module coming back at the timeout"

  # Given - a helper that waits 3 seconds, and a denied second push
  make_script_copy 3
  set_pushes approve deny

  # When - denying it each of the times Duo may ask
  start_script deny
  answer_root_shell
  answer_line "Press Return to start" ""
  answer_line 'What is `prompts`' 3
  answer_after_install 4

  # Then - the old module is back, and the record says how
  expect_script_status 0
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row deny "Tool's exit status" 1
  expect_row deny "Helper's exit status" 3
  expect_row deny "End of the build log" restored
  expect_row deny "Module afterwards" old
  expect_row deny "Times the module was replaced" 2
  expect_row deny "Old module back" "at the timeout"
  expect_row deny "Pushes from the install" 4
  expect_equal "module" "old" "$(read_or_none "${PAM_MODULE_PATH}")"

  return 0
}

# Tests an answer that doesn't match.
test_mismatch() {
  local record

  describe "a mismatch"
  test_case "is recorded, and stops the run before the next case"

  # Given - a build that matches in every way the script can see
  make_script_copy

  # When - the person saw a push that shouldn't have come
  start_script build approve
  answer_root_shell
  answer_line "Press Return to start" ""
  answer_line "How many pushes did the install send?" 1

  # Then - that one row says so, and the next case never starts
  expect_script_status 1
  record="$(read_record)"
  expect_contains "row" \
    "| Pushes from the install | 0 | 1 | **MISMATCH** |" "${record}"
  expect_missing "other mismatches" "MISMATCH" "${record/MISMATCH/}"
  expect_contains "message" "build didn't go as expected, so this stopped" \
    "${TERMINAL_TEXT}"
  expect_missing "next case" "=== approve" "${TERMINAL_TEXT}"
  expect_missing "next case's table" "## approve" "${record}"
  expect_equal "sudo calls" "none" "$(read_or_none "${SANDBOX}/sudo-calls")"

  return 0
}

# Tests a run that names no case.
test_offering() {
  describe "no case named"
  test_case "offers each case, skips on n, and ends on stop"

  # Given - nothing left from before
  make_script_copy

  # When - skipping the first, running the second and stopping at the third
  start_script
  answer_root_shell
  answer_line "Run cached-ticket" n
  answer_line "Run build" y
  answer_line "Press Return to start" ""
  answer_line "How many pushes did the install send?" 0
  answer_line "Run approve" stop

  # Then - only the second ran
  expect_script_status 0
  expect_missing "skipped case" "=== cached-ticket" "${TERMINAL_TEXT}"
  expect_missing "case after the stop" "Run deny" "${TERMINAL_TEXT}"
  expect_row build "Module afterwards" untouched
  expect_missing "other cases" "## approve" "$(read_record)"

  return 0
}

# Tests what's printed before anything is installed.
test_undo_first() {
  local undo_line

  describe "before a case starts"
  test_case "prints its undo, and can still be stopped"

  # Given - a sandbox ready for an install
  make_script_copy

  # When - stopping it where it waits to start
  start_script approve
  answer_root_shell
  await_text "Press Return to start"
  press_interrupt

  # Then - each step of the undo was there, and sudo was asked for nothing
  expect_script_status 130

  for undo_line in "To undo it:" \
    "cp -p ${PAM_MODULE_PATH}.before-tests ${PAM_MODULE_PATH}.new" \
    "mv -f ${PAM_MODULE_PATH}.new ${PAM_MODULE_PATH}" \
    "rm -f ${SWAPPED_FLAG}" "rm -f ${CONFIRMED_FLAG}"; do
    expect_contains "${undo_line}" "${undo_line}" \
      "${TERMINAL_TEXT%%Press Return to start*}"
  done

  expect_equal "sudo calls" "none" "$(read_or_none "${SANDBOX}/sudo-calls")"

  return 0
}

run_module_tests "real-test cases" \
  test_approve \
  test_build \
  test_cached_ticket \
  test_deny \
  test_mismatch \
  test_offering \
  test_undo_first
exit "$?"
