#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves when the restart case is picked up again, and when it's refused.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# The notes of a case that began in another boot.
typeset -gra NOTES=(
  "AAAA-1111" 12345 "${(l:64::0123456789abcdef:):-}" "2026-12-23T042640"
)

# The boot the stand-in sysctl names.
typeset -g FAKE_BOOT=""

# Stands in for the person, who says yes unless the test named `yes`.
ask_yes() {
  record_call "${1}"
  succeeds yes

  return "$?"
}

# Checks that the case is refused, and whether its notes are `kept` or `gone`.
expect_case_refused() {
  local notes=gone

  call_part resume_restart
  expect_equal "${1}" "1" "${CALL_STATUS}"
  expect_contains "${1}'s message" "${2}" "${CALL_OUTPUT}"

  if [[ -e ${RESTART_FILE} ]]; then
    notes=kept
  fi

  expect_equal "${1}'s notes" "${3}" "${notes}"
  expect_equal "${1}'s record" "" "${RECORD_FILE}"

  return 0
}

# Writes the notes, in the boot after them.
make_notes() {
  typeset -g FAKE_BOOT="BBBB-2222" RECORD_FILE=""
  print -rl -- "${NOTES[@]}" > "${RESTART_FILE}"

  return "$?"
}

# Writes the tool, which only prints a line and ends with a status.
make_tool() {
  print -rl -- '#!/bin/sh' "echo \"${1}\" >&2" 'echo "$*" > "${0}-arguments"' \
    "exit ${2}" > "${TOOL_PATH}"
  chmod 755 "${TOOL_PATH}"

  return "$?"
}

# Stands in for the record, which has tests of its own.
start_record() {
  record_call start_record
  typeset -g RECORD_FILE="a new one"

  return 0
}

# Stands in for the ID macOS gives this boot.
sysctl() {
  if [[ "$*" != "-n kern.bootsessionuuid" ]]; then
    refuse_real_tool sysctl

    return "$?"
  fi

  print -r -- "${FAKE_BOOT}"
  succeeds sysctl

  return "$?"
}

# Tests picking the case up again.
test_resume() {
  local record_file="${RECORDS_DIR}/${NOTES[4]}.md"

  describe "resume_restart"
  test_case "goes on with the case's own record"

  # Given - its notes, and its record
  make_notes
  : > "${record_file}"

  # When/Then - it's that one
  call_part resume_restart
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "record" "${record_file}" "${RECORD_FILE}"
  expect_equal "calls" "" "$(read_calls)"

  test_case "starts a new record when that one is gone, or is a link"

  # When/Then - it's gone
  make_notes
  rm -f -- "${record_file}"
  call_part resume_restart
  expect_equal "gone" "a new one" "${RECORD_FILE}"

  # When/Then - something put a link there
  make_notes
  : > "${SANDBOX}/elsewhere"
  ln -s "${SANDBOX}/elsewhere" "${record_file}"
  call_part resume_restart
  expect_equal "link" "a new one" "${RECORD_FILE}"

  return 0
}

# Tests each reason not to.
test_resume_refusals() {
  describe "resume_restart, when it can't go on"
  test_case "refuses when there's no case, or the boot can't be told"

  # When/Then - there are no notes
  typeset -g RECORD_FILE=""
  expect_case_refused "no case" "there's no restart case to finish" gone

  # When/Then - the boot has no ID, which a later try may fix
  make_notes
  typeset -ga FAILING=(sysctl)
  expect_case_refused "no boot" "couldn't tell whether the Mac has restarted" \
    kept
  expect_equal "questions" "" "$(read_calls)"

  test_case "offers to forget a case that can't be finished"

  # When/Then - the Mac hasn't restarted, and the person keeps the notes
  typeset -ga FAILING=(yes)
  typeset -g FAKE_BOOT="${NOTES[1]}"
  expect_case_refused "same boot" "The Mac hasn't restarted" kept

  # When/Then - the person lets them go
  typeset -ga FAILING=()
  expect_case_refused "same boot, forgotten" "The Mac hasn't restarted" gone

  # When/Then - the notes are broken, and so can't be used in any boot
  make_notes
  print -r -- "extra" >> "${RESTART_FILE}"
  expect_case_refused "broken" "can't be read" gone

  return 0
}

# Tests reading the tool's own warning.
test_status_warning() {
  describe "read_status_warning"
  test_case "says whether status warned, however it ended"

  # When/Then - it warns on stderr, and fails
  make_tool "${UNFINISHED_WARNING}, so test sudo now" 1
  call_part read_status_warning
  expect_equal "warned" "yes" "${CALL_OUTPUT}"
  expect_equal "warned's status" "0" "${CALL_STATUS}"
  expect_equal "subcommand" "status" \
    "$(read_if_present "${TOOL_PATH}-arguments")"

  # When/Then - it fails for another reason
  make_tool "WARNING: the last check failed" 1
  call_part read_status_warning
  expect_equal "another warning" "no" "${CALL_OUTPUT}"

  # When/Then - all is well
  make_tool "All is well" 0
  call_part read_status_warning
  expect_equal "no warning" "no" "${CALL_OUTPUT}"

  test_case "looks for the words the tool does print"

  # When/Then - they're in the function that warns
  expect_contains "words" "\"${UNFINISHED_WARNING}" \
    "$(< "${REPO_ROOT}/lib/standing_problems.zsh")"

  return 0
}

run_module_tests "real tests' way back from a restart" \
  test_resume \
  test_resume_refusals \
  test_status_warning
exit "$?"
