#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the real-test script records an install whose first approval isn't
# kept, and never forgets that sudo's setting has to come off again.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_helpers.zsh"
source "${0:A:h}/real_tests_stand_in_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# Runs `no-ticket` up to the question of whether the setting is gone.
run_to_setting_question() {
  set_pushes forget approve
  start_script no-ticket
  answer_root_shell
  await_text "Press Return to start"
  expect_equal "setting note" "" \
    "$(read_or_none "${RECORDS_DIR}/sudo-setting-on")"
  zpty -w -n real_tests $'\n'
  answer_line "How many pushes did the install send?" 1

  return 0
}

# Tests the run after one whose setting wasn't taken away.
test_next_run() {
  describe "the run after the setting stayed on"
  test_case "doesn't start until it's gone"

  # Given - that run's note
  make_script_copy
  : > "${RECORDS_DIR}/sudo-setting-on"

  # When - starting another case, with the setting still there
  start_script approve
  answer_line "Is it gone?" n

  # Then - it refuses before the root shell question
  expect_refusal "before running anything else"
  expect_missing "root shell" "Is a root shell open" "${TERMINAL_TEXT}"

  test_case "starts once it's gone"

  # When - starting it again, with the setting taken away
  start_script approve
  answer_line "Is it gone?" y
  answer_root_shell
  answer_line "Press Return to start" ""
  answer_after_install 2

  # Then - it ran, and the note is gone
  expect_script_status 0
  expect_equal "setting note" "none" \
    "$(read_or_none "${RECORDS_DIR}/sudo-setting-on")"

  return 0
}

# Tests a run that's told the setting is gone.
test_setting_removed() {
  describe "no-ticket"
  test_case "records the refused install, and that the setting is gone"

  # Given - sudo keeping no approval
  make_script_copy

  # When - the install gives up, and the setting is taken away
  run_to_setting_question
  answer_line "Is it gone?" y
  answer_line "Did it print" y

  # Then - nothing was installed, and no note is left
  expect_script_status 0
  expect_missing "mismatch" "MISMATCH" "$(read_record)"
  expect_row no-ticket "Tool's exit status" 1
  expect_row no-ticket "Helper's exit status" 1
  expect_row no-ticket "End of the build log" "password required"
  expect_row no-ticket "Module afterwards" untouched
  expect_row no-ticket "Mark of an unfinished install" "not seen"
  expect_row no-ticket "Pushes from the install" 1
  expect_row no-ticket "sudo setting taken away" yes
  expect_equal "setting note" "none" \
    "$(read_or_none "${RECORDS_DIR}/sudo-setting-on")"

  return 0
}

# Tests a run that's told the setting is still there.
test_setting_still_on() {
  describe "no-ticket with the setting still on"
  test_case "fails, and keeps its note"

  # Given - sudo keeping no approval
  make_script_copy

  # When - the setting isn't taken away
  run_to_setting_question
  answer_line "Is it gone?" n
  answer_line "Did it print" y

  # Then - the run failed, and it and its record say why
  expect_script_status 1
  expect_contains "row" \
    "| sudo setting taken away | yes | no | **MISMATCH** |" "$(read_record)"
  expect_contains "message" \
    "remove /etc/sudoers.d/pam-duo-real-tests before running anything else" \
    "${TERMINAL_TEXT}"
  expect_equal "setting note" "" \
    "$(read_or_none "${RECORDS_DIR}/sudo-setting-on")"

  return 0
}

run_module_tests "real-test sudo setting" \
  test_next_run \
  test_setting_removed \
  test_setting_still_on
exit "$?"
