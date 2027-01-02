#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves what's observed of an install's log, its helper and the module, and
# that no text from a log is ever part of it.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# The helper that prints the lines observe_log looks for. Nothing here runs it.
typeset -gr HELPER_FILE="${REPO_ROOT}/libexec/pam-duo-macos-updater-root"

# Checks that nothing observed holds text from a log.
expect_nothing_private() {
  expect_missing "private text" "canary" "${(j: :)OBSERVED} ${(j: :)DETAILS}"

  return 0
}

# Tests finding the log a case made.
test_case_log() {
  describe "find_case_log"
  test_case "prints nothing when there's no log, or no new one"

  # When/Then - the folder is empty
  call_part find_case_log
  expect_equal "no log" "" "${CALL_OUTPUT}"

  # Given - one from before the case, and a file that isn't a build's
  : > "${LOG_DIR}/build-old.log"
  : > "${LOG_DIR}/check.log"
  touch -t 202612230400 "${LOG_DIR}/build-old.log"
  call_part note_before

  # When/Then - it isn't this case's
  expect_equal "log from before" "${LOG_DIR}/build-old.log" "${BEFORE_LOG}"
  call_part find_case_log
  expect_equal "no new log" "" "${CALL_OUTPUT}"

  test_case "prints the newest, whatever its name"

  # When/Then - a newer one sorts last by name
  : > "${LOG_DIR}/build-z.log"
  touch -t 202612230500 "${LOG_DIR}/build-z.log"
  call_part find_case_log
  expect_equal "last by name" "${LOG_DIR}/build-z.log" "${CALL_OUTPUT}"

  # When/Then - one newer still sorts first
  : > "${LOG_DIR}/build-a.log"
  touch -t 202612230600 "${LOG_DIR}/build-a.log"
  call_part find_case_log
  expect_equal "first by name" "${LOG_DIR}/build-a.log" "${CALL_OUTPUT}"

  return 0
}

# Tests reading the helper's status from what the tool said.
test_helper() {
  local helper_status

  describe "observe_helper"
  test_case "tells each status by the tool's own words for it"

  # Given - a log that ends with private text
  write_log "${PRIVATE_TEXT}"

  for helper_status in {1..5}; do
    # Given - what the tool prints for that status, among other lines
    {
      print -r -- "Ready: ${PRIVATE_TEXT}"
      report_helper_failure "${helper_status}" "${LOG_DIR}/build-1.log"
      print -r -- "Done."
    } > "${SCRATCH_DIR}/output" 2>&1

    typeset -gA OBSERVED=(exit 1)

    # When/Then - it's that one
    call_part observe_helper "${LOG_DIR}/build-1.log"
    expect_equal "status ${helper_status}" "${helper_status}" \
      "${OBSERVED[helper]}"
    expect_nothing_private
  done

  test_case "takes a tool that succeeded for a helper that did"

  # When/Then - the tool's own status is enough
  typeset -gA OBSERVED=(exit 0)
  call_part observe_helper ""
  expect_equal "success" "0" "${OBSERVED[helper]}"

  return 0
}

# Tests what's said when nothing shows how the helper ended.
test_helper_unseen() {
  describe "observe_helper, with nothing to go on"
  test_case "says the helper wasn't seen"

  # Given - a log, and a tool that failed without naming a helper's status
  write_log "${PRIVATE_TEXT}"
  typeset -gA OBSERVED=(exit 1)
  print -r -- "sudo authentication failed" > "${SCRATCH_DIR}/output"

  # When/Then - nothing it said is a helper's
  call_part observe_helper "${LOG_DIR}/build-1.log"
  expect_equal "other words" "not seen" "${OBSERVED[helper]}"

  # When/Then - there's no log
  report_helper_failure 3 "${LOG_DIR}/build-1.log" \
    > "${SCRATCH_DIR}/output" 2>&1
  call_part observe_helper ""
  expect_equal "no log" "not seen" "${OBSERVED[helper]}"

  # When/Then - there's no output, nor a status, as when the window closed
  rm -f -- "${SCRATCH_DIR}/output"
  typeset -gA OBSERVED=()
  call_part observe_helper "${LOG_DIR}/build-1.log"
  expect_equal "no output" "not seen" "${OBSERVED[helper]}"

  return 0
}

# Tests the word for each way a log can end.
test_log() {
  local ending
  local -A words=(
    "proven after 12s" proven
    "proven after 12s on ${PRIVATE_TEXT}" "something else"
    "RESTORE FAILED: ${PRIVATE_TEXT}" "restore failed"
    "restored the previous module" restored
    "sudo: a password is required" "password required"
    "sudo: ${PRIVATE_TEXT}: a password is required" "something else"
  )

  describe "observe_log"
  test_case "knows each ending, whether or not it's the last line"

  for ending in "${(@k)words}"; do
    # When/Then - it's the last line
    typeset -gA DETAILS=()
    write_log "${ending}"
    call_part observe_log "${LOG_DIR}/build-1.log"
    expect_equal "${ending}" "${words[${ending}]}" "${OBSERVED[log]}"
    expect_nothing_private

    # When/Then - sudo printed something after it
    write_log "${ending}" "sudo: ${PRIVATE_TEXT}"
    call_part observe_log "${LOG_DIR}/build-1.log"
    expect_equal "${ending}, then sudo" "${words[${ending}]}" \
      "${OBSERVED[log]}"
    expect_equal "${ending}'s earlier install" "no" "${OBSERVED[earlier]}"
    expect_nothing_private
  done

  return 0
}

# Tests the details beside the log's ending, and an earlier install's line.
test_log_details() {
  local helper_text line

  describe "observe_log, with more to say"
  test_case "notes how long the proof took"

  # When/Then - only the number is kept
  write_log "proven after 12s"
  call_part observe_log "${LOG_DIR}/build-1.log"
  expect_equal "detail" "after 12 seconds" "${DETAILS[log]}"

  test_case "sees that an earlier install was finished first"

  # When - its line is there, then how this one ended
  write_log "${EARLIER_INSTALL_LINE}; restoring first" "proven after 9s"
  call_part observe_log "${LOG_DIR}/build-1.log"

  # Then - both are noted
  expect_equal "earlier" "yes" "${OBSERVED[earlier]}"
  expect_equal "log" "proven" "${OBSERVED[log]}"

  test_case "looks for lines the helper does print"

  # Given - the helper's text
  helper_text="$(< "${HELPER_FILE}")"

  # When/Then - each is in it, from the line's start
  for line in "${EARLIER_INSTALL_LINE}" 'proven after ${waited}s"' \
    "RESTORE FAILED" 'restored the previous module"'; do
    expect_contains "${line}" "-- \"${line}" "${helper_text}"
  done

  return 0
}

# Tests a case that left no log.
test_log_missing() {
  describe "observe_log, with nothing to read"
  test_case "says so when there's no log"

  # When/Then - none was found, or it's gone
  call_part observe_log ""
  expect_equal "none" "no log" "${OBSERVED[log]}"
  call_part observe_log "${LOG_DIR}/missing.log"
  expect_equal "gone" "no log" "${OBSERVED[log]}"

  return 0
}

# Tests which module is in place, when only a replacement could tell.
test_module() {
  describe "observe_module"
  test_case "says when it's untouched"

  # Given - a module, as it was before the case
  replace_module old
  call_part note_before
  OBSERVED[log]="no log"

  # When/Then - nothing happened
  call_part observe_module
  expect_equal "untouched" "untouched" "${OBSERVED[module]}"
  expect_equal "detail" "${BEFORE_CHECKSUM[1,12]}" "${DETAILS[module]}"

  test_case "takes the same contents in a new file for the old module only \
when it was seen going back"

  # Given - a new file with the old contents
  replace_module old

  # When/Then - it was replaced once, so the build gave the same bytes
  typeset -ga SWAP_TIMES=(1798000001.5)
  call_part observe_module
  expect_equal "same bytes" "new" "${OBSERVED[module]}"

  # When/Then - the log says it was restored
  OBSERVED[log]=restored
  call_part observe_module
  expect_equal "logged" "old" "${OBSERVED[module]}"

  # When/Then - the watcher saw it replaced twice
  OBSERVED[log]="no log"
  typeset -ga SWAP_TIMES=(1798000001.5 1798000009.5)
  call_part observe_module
  expect_equal "seen" "old" "${OBSERVED[module]}"

  return 0
}

# Tests other contents, and no module at all.
test_module_changed() {
  describe "observe_module, with other contents"
  test_case "says it's new, even after a restore that should have undone it"

  # Given - a module, then another
  replace_module old
  call_part note_before
  replace_module new
  OBSERVED[log]=restored

  # When/Then - the contents decide
  call_part observe_module
  expect_equal "new" "new" "${OBSERVED[module]}"

  test_case "says when it's missing"

  # When/Then - there's no file
  rm -f -- "${PAM_MODULE_PATH}"
  call_part observe_module
  expect_equal "missing" "missing" "${OBSERVED[module]}"
  expect_equal "detail" "none" "${DETAILS[module]}"

  return 0
}

# Writes an install's log from the lines it's given, after a build's own.
write_log() {
  print -rl -- "built in ${PRIVATE_TEXT}" "$@" > "${LOG_DIR}/build-1.log"

  return "$?"
}

run_module_tests "real tests' observations" \
  test_case_log \
  test_helper \
  test_helper_unseen \
  test_log \
  test_log_details \
  test_log_missing \
  test_module \
  test_module_changed
exit "$?"
