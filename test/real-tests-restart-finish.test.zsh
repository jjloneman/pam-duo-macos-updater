#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves that the restart case passes only when the restart itself matched and
# an install after it did too, in however many tries.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# The notes of a case that began in another boot.
typeset -gra NOTES=(
  "AAAA-1111" 12345 "${(l:64::0123456789abcdef:):-}" "2026-12-23T042640"
)

# Stands in for the install, which a test may not want at all.
install_after_restart() {
  record_call install_after_restart

  return 0
}

# Reads the notes, as each try does, with the old module back in place.
load_with_old_module() {
  local old_checksum

  replace_module old
  old_checksum="$(checksum_of "${PAM_MODULE_PATH}")"
  call_part load_restart
  typeset -g BEFORE_CHECKSUM="${old_checksum}"
  typeset -g RECORD_FILE="${SANDBOX}/record.md"

  return 0
}

# Writes the notes.
make_notes() {
  print -rl -- "${NOTES[@]}" > "${RESTART_FILE}"

  return "$?"
}

# Stands in for reading the helper's own time limit.
read_confirm_timeout() {
  return 0
}

# Stands in for what's printed once a case doesn't match.
say_stopped() {
  record_call say_stopped

  return 0
}

# Stands in for the ID macOS gives this boot, which isn't the one in the notes.
sysctl() {
  if [[ "$*" != "-n kern.bootsessionuuid" ]]; then
    refuse_real_tool sysctl

    return "$?"
  fi

  print -r -- "BBBB-2222"

  return "$?"
}

# Tests whether a case that matched can pass with no install after it.
test_finish() {
  describe "finish_restart"
  test_case "installs, and passes"

  # Given - a restart an earlier try judged, and its new module with the mark
  make_notes
  print -r -- match >> "${RESTART_FILE}"
  replace_module new
  print -r -- "11.5 $(read_file_number) yes" > "${WATCH_FILE}"
  : > "${SWAPPED_FLAG}"

  # When/Then - it goes on
  call_part finish_restart
  expect_equal "with the mark" "0" "${CALL_STATUS}"
  expect_contains "install" "install_after_restart" "$(read_calls)"

  test_case "neither installs nor passes once the mark is gone"

  # Given - someone removed the mark alone
  rm -f -- "${SWAPPED_FLAG}" "${SANDBOX}/calls"

  # When/Then - that module was never proven, so it stops
  call_part finish_restart
  expect_equal "without the mark" "1" "${CALL_STATUS}"
  expect_missing "install" "install_after_restart" "$(read_calls)"
  expect_contains "message" "say_stopped" "$(read_calls)"

  return 0
}

# Tests a restart that didn't match, with an install after it that did.
test_finish_mismatch() {
  describe "finish_restart, after a mismatch"
  test_case "installs, and still fails"

  # Given - an earlier try's verdict, and the new module with the mark
  make_notes
  print -r -- mismatch >> "${RESTART_FILE}"
  replace_module new
  print -r -- "11.5 $(read_file_number) yes" > "${WATCH_FILE}"
  : > "${SWAPPED_FLAG}"

  # When/Then - the good install doesn't make up for it
  call_part finish_restart
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "install" "install_after_restart" "$(read_calls)"
  expect_missing "end" "The restart case matched." "${CALL_OUTPUT}"

  return 0
}

# Tests what's made of the restart.
test_judge() {
  describe "judge_restart"
  test_case "passes what the restart should have left, and keeps that"

  # Given - a swap that was seen, and the old module back
  make_notes
  load_with_old_module
  print -r -- "11.5 1 yes" > "${WATCH_FILE}"

  # When/Then - it matches
  call_part judge_restart
  expect_equal "good" "0" "${CALL_STATUS}"
  expect_equal "good's notes" "${(F)NOTES}
match" "$(< "${RESTART_FILE}")"

  return 0
}

# Tests that later tries go by the first one, whatever its install left.
test_judge_again() {
  describe "judge_restart, in a later try"
  test_case "never passes a restart that didn't match"

  # Given - no swap was seen
  make_notes
  load_with_old_module
  call_part judge_restart
  expect_equal "first look" "1" "${CALL_STATUS}"

  # When - a later install's swap makes it look right
  print -r -- "11.5 1 yes" > "${WATCH_FILE}"
  load_with_old_module
  call_part judge_restart

  # Then - it still fails, and is noted once
  expect_equal "better look" "1" "${CALL_STATUS}"
  expect_contains "reason" "judged the restart: mismatch." "${CALL_OUTPUT}"
  expect_equal "notes" "${(F)NOTES}
mismatch" "$(< "${RESTART_FILE}")"

  test_case "still passes one that did"

  # Given - a match, then a module and a mark that a failed restore left
  print -rl -- "${NOTES[@]}" match > "${RESTART_FILE}"
  load_with_old_module
  replace_module third
  : > "${SWAPPED_FLAG}"

  # When/Then - it passes, and only what the install should do has changed
  call_part judge_restart
  expect_equal "worse look" "0" "${CALL_STATUS}"
  expect_equal "state" "unclear" "${OBSERVED[state]}"
  expect_equal "earlier install" "yes" "$(find_expected after-restart earlier)"

  return 0
}

run_module_tests "real tests' end of the restart case" \
  test_finish \
  test_finish_mismatch \
  test_judge \
  test_judge_again
exit "$?"
