#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the restart case's notes survive, and what's made of them afterwards.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# Good notes, a line each, as save_restart writes them.
typeset -gra GOOD_NOTES=(
  "0A1B2C3D-0000-4E5F-8A9B-0123456789AB" 12345
  "${(l:64::0123456789abcdef:):-}" "2026-12-23T042640"
)

# Stands in for the person, who says yes unless the test named `yes`.
ask_yes() {
  record_call "${1}"
  succeeds yes

  return "$?"
}

# Checks that notes are refused, and change nothing.
expect_notes_refused() {
  call_part load_restart
  expect_equal "${1}" "1" "${CALL_STATUS}"
  expect_equal "${1}'s effect" "" \
    "${RESTART_BOOT}${BEFORE_NUMBER}${BEFORE_CHECKSUM}${RESTART_RECORD}"

  return 0
}

# Stands in for Return.
pause() {
  record_call "${1}"

  return 0
}

# Stands in for the record, which has tests of its own.
start_record() {
  record_call start_record

  return 0
}

# Stands in for the disk, as the real one may be busy for seconds.
sync() {
  record_call sync

  return 0
}

# Stands in for the ID macOS gives this boot.
sysctl() {
  if [[ "$*" != "-n kern.bootsessionuuid" ]]; then
    refuse_real_tool sysctl

    return "$?"
  fi

  print -r -- "${GOOD_NOTES[1]}"
  succeeds sysctl

  return "$?"
}

# Tests forgetting a restart that never came.
test_abandon() {
  describe "abandon_restart"
  test_case "forgets it, and says so in the record"

  # Given - its notes
  : > "${RESTART_FILE}"

  # When - giving up
  call_part abandon_restart

  # Then - it asked first
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_contains "question" "press Return to forget this case" "$(read_calls)"
  expect_equal "notes" "" "$(print -r -- "${RESTART_FILE}"(N))"
  expect_equal "record" "
## restart

Not tested: the install ended before a restart." \
    "$(read_if_present "${RECORD_FILE}")"

  return 0
}

# Tests what the mark and the module say happened.
test_classify() {
  local new_number

  describe "classify_restart"
  test_case "says nothing without a swap"

  # Given - a module that was replaced, which the watcher didn't see
  replace_module old
  call_part note_before
  replace_module new

  # When/Then - it can't be told from any other
  call_part classify_restart
  expect_equal "unseen" "no swap was seen" "${OBSERVED[state]}"

  test_case "tells the new module with its mark from without"

  # When/Then - the watcher saw it
  new_number="$(read_file_number)"
  typeset -ga SWAP_NUMBERS=("${new_number}")
  call_part classify_restart
  expect_equal "no mark" "new module without the mark" "${OBSERVED[state]}"
  : > "${SWAPPED_FLAG}"
  call_part classify_restart
  expect_equal "mark" "new module with the mark" "${OBSERVED[state]}"

  return 0
}

# Tests a module that isn't the new one.
test_classify_others() {
  describe "classify_restart, once the new module is gone"
  test_case "takes only the old contents without the mark for the old module"

  # Given - a module that was replaced, which the watcher saw, then put back
  replace_module old
  call_part note_before
  typeset -ga SWAP_NUMBERS=(1)
  replace_module old

  # When/Then - the mark is still there, then it isn't
  : > "${SWAPPED_FLAG}"
  call_part classify_restart
  expect_equal "old and mark" "unclear" "${OBSERVED[state]}"
  rm -f -- "${SWAPPED_FLAG}"
  call_part classify_restart
  expect_equal "old" "old module without the mark" "${OBSERVED[state]}"

  # When/Then - it's neither, or gone
  replace_module other
  call_part classify_restart
  expect_equal "other" "unclear" "${OBSERVED[state]}"
  rm -f -- "${PAM_MODULE_PATH}"
  call_part classify_restart
  expect_equal "gone" "unclear" "${OBSERVED[state]}"

  return 0
}

# Tests notes that were changed, cut short or aren't there.
test_load_refusals() {
  local wrong_line
  local -a notes
  local -a wrong_lines=(
    "1|" "1|boot" "1|0A1B/2C" "2|" "2|12a" "2|-5" "3|none"
    "3|${GOOD_NOTES[3]}0" "3|${GOOD_NOTES[3]/a/A}" "4|" "4|../2026" "4|a/b"
    "4|2026.12" "4|/2026" "4|2026 12"
  )

  describe "load_restart, with notes that aren't right"
  test_case "refuses a file that's missing, or has too few or many lines"

  # When/Then - none, then each count
  expect_notes_refused "missing"
  print -rl -- "${(@)GOOD_NOTES[1,3]}" > "${RESTART_FILE}"
  expect_notes_refused "three lines"
  print -rl -- "${GOOD_NOTES[@]}" 1 > "${RESTART_FILE}"
  expect_notes_refused "five lines"
  : > "${RESTART_FILE}"
  expect_notes_refused "no lines"

  test_case "refuses each line that isn't what it should be"

  for wrong_line in "${wrong_lines[@]}"; do
    # Given - good notes but for that line
    notes=("${GOOD_NOTES[@]}")
    notes[${wrong_line%%|*}]="${wrong_line#*|}"
    print -rl -- "${notes[@]}" > "${RESTART_FILE}"

    # When/Then - none of it is used
    expect_notes_refused "line ${wrong_line}"
  done

  return 0
}

# Tests keeping the case after an install that proved nothing.
test_offer_retry() {
  describe "offer_retry"
  test_case "asks only while there are notes, and goes by the answer"

  # When/Then - the install was proven, so there are none
  call_part offer_retry
  expect_equal "no notes' questions" "" "$(read_calls)"

  # When/Then - the person keeps them
  : > "${RESTART_FILE}"
  call_part offer_retry
  expect_contains "question" "run after-restart again" "$(read_calls)"
  expect_equal "kept" "${RESTART_FILE}" "$(print -r -- "${RESTART_FILE}"(N))"

  # When/Then - the person lets them go
  typeset -ga FAILING=(yes)
  call_part offer_retry
  expect_equal "gone" "" "$(print -r -- "${RESTART_FILE}"(N))"

  return 0
}

# Tests that notes come back as they were written.
test_save_and_load() {
  describe "save_restart and load_restart"
  test_case "give back the same values"

  # Given - a case that's about to restart the Mac
  typeset -g BEFORE_NUMBER="${GOOD_NOTES[2]}" BEFORE_CHECKSUM="${GOOD_NOTES[3]}"
  typeset -g RECORD_FILE="${RECORDS_DIR}/${GOOD_NOTES[4]}.md"

  # When - saving, and loading in a run that knows nothing
  call_part save_restart
  expect_equal "saving" "0" "${CALL_STATUS}"
  reset_parts
  call_part load_restart

  # Then - it's all back, and was flushed to disk
  expect_equal "loading" "0" "${CALL_STATUS}"
  expect_equal "values" "${(F)GOOD_NOTES}" "${RESTART_BOOT}
${BEFORE_NUMBER}
${BEFORE_CHECKSUM}
${RESTART_RECORD}"
  expect_equal "flush" "sync" "$(read_calls)"
  expect_equal "half-written notes" "" "$(print -r -- "${RESTART_FILE}".*(N))"

  test_case "save nothing when this boot can't be told from the next"

  # Given - no ID
  rm -f -- "${RESTART_FILE}"
  typeset -ga FAILING=(sysctl)

  # When/Then - it fails, before the install could start
  call_part save_restart
  expect_equal "no boot" "1" "${CALL_STATUS}"
  expect_equal "notes" "" "$(print -r -- "${RESTART_FILE}"(N))"

  return 0
}

run_module_tests "real tests' restart" \
  test_abandon \
  test_classify \
  test_classify_others \
  test_load_refusals \
  test_offer_retry \
  test_save_and_load
exit "$?"
