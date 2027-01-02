# Writes what a run saw.
#
# - Sourced by `scripts/real-tests.zsh`. Each row is written as soon as it's
#   known, so a run that stops early still leaves what it found.

# This run's record, once it has one.
typeset -g RECORD_FILE=""

# Where the records go, and this script's notes, readable by this user alone.
typeset -gr RECORDS_DIR="${STATE_DIR}/real-tests"

# How much of a checksum is recorded, which is enough to compare two.
typeset -gri SHORT_CHECKSUM_LENGTH=12

# Adds a line to the record, and stops the script if it can't.
#
# - A result that couldn't be written down would be lost with the terminal.
add_line() {
  if ! print -r -- "${1}" >> "${RECORD_FILE}"; then
    fail "couldn't write to ${RECORD_FILE}"
    exit 1
  fi

  return 0
}

# Records one check, and returns 1 if it doesn't match.
#
# - It takes the check's name, what was expected, what was seen, and a detail
#   that may differ from run to run, such as a time.
add_result() {
  local detail="${4:-}" expected="${2}" label="${CHECK_LABELS[${1}]:-${1}}"
  local observed="${3}" result=match
  local -i status_code=0

  if ! is_expected "${expected}" "${observed}"; then
    result="**MISMATCH**"
    status_code=1
  fi

  add_line "| ${label} | ${expected} | ${observed} | ${result} | ${detail} |"
  print -r -- "  ${result//\*/}: ${label}: ${observed} (expected ${expected})"

  return "${status_code}"
}

# Prints a file's checksum, or `none` if it can't be read.
checksum_of() {
  local checksum

  if ! checksum="$(shasum -a 256 -- "${1}" 2> /dev/null)"; then
    print -r -- "none"

    return 0
  fi

  print -r -- "${checksum%% *}"

  return 0
}

# Prints the commit under test, and whether anything was changed since.
describe_commit() {
  local changes commit

  commit="$(git -C "${REPO_DIR}" rev-parse --short HEAD 2> /dev/null)"

  if [[ -z ${commit} ]]; then
    print -r -- "unknown"

    return 0
  fi

  if ! changes="$(git -C "${REPO_DIR}" status --porcelain 2> /dev/null)"; then
    changes="unknown"
  fi

  if [[ -n ${changes} ]]; then
    commit+=" (modified)"
  fi

  print -r -- "${commit}"

  return 0
}

# Prints the versions in the installed module.
describe_module() {
  if ! read_module_versions "${PAM_MODULE_PATH}" 2> /dev/null; then
    print -r -- "unknown"

    return 0
  fi

  print -r -- "OpenSSL ${module_openssl}, duo_unix ${module_duo}"

  return 0
}

# Starts a case's table.
start_case_table() {
  add_line ""
  add_line "## ${1}"
  add_line ""
  add_line "| Check | Expected | Observed | Result | Detail |"
  add_line "| :---- | :------- | :------- | :----- | :----- |"

  return 0
}

# Starts this run's record, unless it has one.
start_record() {
  local helper_checksum record_name

  if [[ -n ${RECORD_FILE} ]]; then
    return 0
  fi

  helper_checksum="$(checksum_of "${HELPER_PATH}")"
  record_name="$(strftime %Y-%m-%dT%H%M%S "${EPOCHSECONDS}")"
  typeset -g RECORD_FILE="${RECORDS_DIR}/${record_name}.md"

  add_line "# Real test run"
  add_line ""
  add_line "- Date: $(strftime "%Y-%m-%d %H:%M" "${EPOCHSECONDS}")"
  add_line "- Commit: $(describe_commit)"
  add_line "- macOS $(sw_vers -productVersion), zsh ${ZSH_VERSION}"
  add_line "- Module before: $(describe_module)"
  add_line "- Helper's checksum: ${helper_checksum[1,SHORT_CHECKSUM_LENGTH]}"
  print -r -- "Recording to ${RECORD_FILE}"

  return 0
}
