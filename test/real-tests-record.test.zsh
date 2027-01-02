#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves what a run writes down, and that it stops when it can't.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# Adds a line to the record, and says so if it's still running after that.
add_line_and_go_on() {
  add_line "a result"
  print -r -- "went on"

  return 0
}

# Stands in for git, with one commit and, if the test says so, a change.
git() {
  case "$*" in
    "-C ${REPO_DIR} rev-parse --short HEAD")
      if succeeds commit; then
        print -r -- "abc1234"
      fi
      ;;
    "-C ${REPO_DIR} status --porcelain")
      if ! succeeds clean; then
        print -r -- " M ${PRIVATE_TEXT}"
      fi

      succeeds git-status

      return "$?"
      ;;
    *)
      refuse_real_tool git

      return "$?"
      ;;
  esac

  return 0
}

# Stands in for `lib/pam_module.zsh`.
read_module_versions() {
  if ! succeeds read_module_versions; then
    print -r -u2 -- "couldn't read ${PRIVATE_TEXT}"

    return 1
  fi

  typeset -g module_duo="2.3.0" module_openssl="3.5.9"

  return 0
}

# Stands in for the clock, which shows FAKE_NOW.
strftime() {
  builtin strftime "${1}" "${FAKE_NOW}"

  return "$?"
}

# Stands in for macOS's own version.
sw_vers() {
  print -r -- "27.3"

  return 0
}

# Tests one line, and a record that can't be written.
test_add_line() {
  describe "add_line"
  test_case "adds to the end of the record"

  # When - adding two lines, one of them like an option
  call_part add_line "first"
  call_part add_line "-n"

  # Then - both are there as they are
  expect_equal "record" "first
-n" "$(read_if_present "${RECORD_FILE}")"

  test_case "ends the script when the record can't be written"

  # Given - a folder that isn't there
  typeset -g RECORD_FILE="${SANDBOX}/missing/record.md"

  # When - adding a line
  call_part in_subshell add_line_and_go_on

  # Then - nothing after it runs
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "couldn't write to ${RECORD_FILE}" "${CALL_OUTPUT}"
  expect_missing "what follows" "went on" "${CALL_OUTPUT}"

  return 0
}

# Tests one check's row, and what's said on the terminal.
test_add_result() {
  describe "add_result"
  test_case "writes and prints a match"

  # When - recording one, with a detail
  call_part add_result log proven proven "after 12 seconds"

  # Then - it succeeds, and says so
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "row" \
    "| End of the build log | proven | proven | match | after 12 seconds |" \
    "$(read_if_present "${RECORD_FILE}")"
  expect_equal "output" \
    "  match: End of the build log: proven (expected proven)" "${CALL_OUTPUT}"

  test_case "writes and prints a mismatch"

  # Given - a new record
  rm -f -- "${RECORD_FILE}"

  # When - recording one, without a detail
  call_part add_result exit 0 1

  # Then - it fails, and says so
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "row" "| Tool's exit status | 0 | 1 | **MISMATCH** |  |" \
    "$(read_if_present "${RECORD_FILE}")"
  expect_equal "output" "  MISMATCH: Tool's exit status: 1 (expected 0)" \
    "${CALL_OUTPUT}"

  return 0
}

# Tests a file's checksum.
test_checksum() {
  local wanted

  describe "checksum_of"
  test_case "prints only the checksum, or none for a file that's missing"

  # Given - a file with a space in its name
  print -r -- "module" > "${SANDBOX}/a file"
  wanted="$(shasum -a 256 < "${SANDBOX}/a file")"

  # When/Then - it's read
  call_part checksum_of "${SANDBOX}/a file"
  expect_equal "file" "${wanted%% *}" "${CALL_OUTPUT}"

  # When/Then - there's no such file
  call_part checksum_of "${SANDBOX}/missing"
  expect_equal "missing" "none" "${CALL_OUTPUT}"
  expect_equal "missing's status" "0" "${CALL_STATUS}"

  return 0
}

# Tests how the commit and the module are described.
test_descriptions() {
  local failing_step
  local -A commits=(
    clean "abc1234 (modified)"
    commit "unknown"
    git-status "abc1234 (modified)"
    nothing "abc1234"
  )

  describe "describe_commit"
  test_case "says when something may have changed, or there's no commit"

  for failing_step in "${(@k)commits}"; do
    # Given - that failure
    typeset -ga FAILING=("${failing_step}")

    # When/Then - it's in the description
    call_part describe_commit
    expect_equal "${failing_step}" "${commits[${failing_step}]}" \
      "${CALL_OUTPUT}"
  done

  describe "describe_module"
  test_case "prints the versions, or unknown"

  # When/Then - it can be read
  typeset -ga FAILING=()
  call_part describe_module
  expect_equal "versions" "OpenSSL 3.5.9, duo_unix 2.3.0" "${CALL_OUTPUT}"

  # When/Then - it can't, and the reason stays out of the record
  typeset -ga FAILING=(read_module_versions)
  call_part describe_module
  expect_equal "unreadable" "unknown" "${CALL_OUTPUT}"

  return 0
}

# Tests a record's name and its header.
test_start_record() {
  local checksum

  describe "start_record"
  test_case "names a new record after the time, and writes its header"

  # Given - a helper, and no record yet
  typeset -g RECORD_FILE=""
  print -r -- "helper" > "${HELPER_PATH}"
  checksum="$(shasum -a 256 < "${HELPER_PATH}")"

  # When - starting one
  call_part start_record

  # Then - it's in the records folder, and whole
  expect_equal "file" "${RECORDS_DIR}/2026-12-23T042640.md" "${RECORD_FILE}"
  expect_equal "header" "# Real test run

- Date: 2026-12-23 04:26
- Commit: abc1234
- macOS 27.3, zsh ${ZSH_VERSION}
- Module before: OpenSSL 3.5.9, duo_unix 2.3.0
- Helper's checksum: ${checksum[1,12]}" "$(read_if_present "${RECORD_FILE}")"

  test_case "leaves a record that's been started alone"

  # Given - a line of its own
  print -r -- "only this" > "${RECORD_FILE}"

  # When - starting again
  call_part start_record

  # Then - nothing was added or said
  expect_equal "record" "only this" "$(read_if_present "${RECORD_FILE}")"
  expect_equal "output" "" "${CALL_OUTPUT}"

  return 0
}

run_module_tests "real tests' record" \
  test_add_line \
  test_add_result \
  test_checksum \
  test_descriptions \
  test_start_record
exit "$?"
