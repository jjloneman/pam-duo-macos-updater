#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the reports say which releases are held, and how an install ended.

# The helper, whose exit statuses the reports put into words.
typeset -gr HELPER_FILE="${0:A:h:h}/libexec/pam-duo-macos-updater-root"

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# The highest status a process can exit with.
typeset -gri MAX_EXIT_STATUS=255

# The newest releases and targets, which `lib/releases.zsh` sets.
typeset -g latest_duo="" latest_openssl=""
typeset -g latest_duo_published=0 latest_openssl_published=0
typeset -g target_duo="" target_openssl=""

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/reports.zsh"

# Lists the helper's exit statuses, as `<name> <status>`, one a line.
#
# - It only reads the helper's text, as nothing here may run it.
list_helper_statuses() {
  sed -nE 's/^typeset -gri (EXIT_[A-Z_]+)=([0-9]+)$/\1 \2/p' "${HELPER_FILE}"

  return "$?"
}

# Lists every status that has words of its own, rather than only its number.
list_worded_statuses() {
  local -i helper_status

  : > "${SANDBOX}/empty.log"

  for helper_status in {0..${MAX_EXIT_STATUS}}; do
    report_helper_failure "${helper_status}" "${SANDBOX}/empty.log" 2> /dev/null

    if [[ ${last_error} != *"ended with status ${helper_status}:"* ]]; then
      print -r -- "${helper_status}"
    fi
  done

  return 0
}

# Tests that the helper and the reports agree on what each status means.
test_exit_codes() {
  local constant_line constant_name helper_status
  local -a constant_lines failure_statuses
  local -A words_by_constant=(
    EXIT_REFUSED "the install was refused"
    EXIT_RESTORED "no Duo approval arrived"
    EXIT_RESTORED_AFTER_SIGNAL "the install was interrupted"
    EXIT_RESTORE_FAILED "RESTORE FAILED"
  )

  : > "${SANDBOX}/empty.log"
  constant_lines=(${(f)"$(list_helper_statuses)"})

  describe "report_helper_failure and the helper's EXIT_* constants"
  test_case "agree on what each status means"

  # When/Then - 0 is the only success, so it needs no words
  expect_contains "proven" " EXIT_PROVEN 0 " " ${constant_lines[*]} "

  for constant_line in "${(@)constant_lines:#EXIT_PROVEN *}"; do
    constant_name="${constant_line% *}"
    helper_status="${constant_line#* }"
    failure_statuses+=("${helper_status}")

    # When - reporting the status the helper gives it
    call report_helper_failure "${helper_status}" "${SANDBOX}/empty.log"

    # Then - the words are for that ending
    expect_contains "${constant_name}" \
      "${words_by_constant[${constant_name}]:-words for ${constant_name}}" \
      "${last_error}"
  done

  # When/Then - no status has words unless the helper can end with it
  expect_equal "statuses" "${(F)${(@on)failure_statuses}}" \
    "$(list_worded_statuses)"

  return 0
}

# Tests what's said about releases still waiting out the moratorium.
test_held_releases() {
  describe "report_held_releases"
  test_case "names each newer release, and when it can be installed"

  # Given - newer releases of both, published at different times
  typeset -g latest_openssl="3.5.11" latest_openssl_published="${FAKE_NOW}"
  typeset -g latest_duo="2.4.0" latest_duo_published="$((FAKE_NOW - 86400))"
  typeset -g target_openssl="3.5.10" target_duo="2.3.0"

  # When - reporting them
  call report_held_releases

  # Then - each has the day its five days are up
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" \
    "OpenSSL 3.5.11 is held by the 5-day moratorium until 2026-12-28.
duo_unix 2.4.0 is held by the 5-day moratorium until 2026-12-27." \
    "${CALL_OUTPUT}"

  test_case "says nothing when the targets are the newest"

  # Given - targets at, and past, the newest release
  typeset -g target_openssl="3.5.11" target_duo="2.10.0"

  # When - reporting them
  call report_held_releases

  # Then - nothing is held
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  test_case "refuses to run without its arguments"

  # When/Then - calling it with none
  expect_needs_arguments report_held_release

  return 0
}

# Tests what's said for each way the helper can end.
test_helper_failure() {
  local helper_status log_tail words
  local log_file="${SANDBOX}/install.log"
  local refused="the install was refused, so the new module wasn't installed"
  local -A words_by_status=(
    2 "${refused}; see ${log_file}"
    3 "no Duo approval arrived, so the old module was restored"
    4 "the install was interrupted, so the old module was restored"
    5 "RESTORE FAILED: test sudo now, and see the playbook; log: ${log_file}"
    9 "the helper ended with status 9: test sudo; ${log_file}"
  )

  describe "report_helper_failure"
  test_case "gives each status its own words, then the end of the log"

  # Given - a log of seven lines
  print -rl -- log-{1..7} > "${log_file}"
  log_tail="$(print -rl -- log-{6..7})"

  for helper_status in "${(@k)words_by_status}"; do
    words="${words_by_status[${helper_status}]}"

    # When - reporting the status
    call report_helper_failure "${helper_status}" "${log_file}"

    # Then - it says what happened, with the last two lines
    expect_equal "status ${helper_status}'s reason" "${words}" "${last_error}"
    expect_equal "status ${helper_status}'s output" \
      "pam-duo-macos-updater: ${words}
${log_tail}" "${CALL_OUTPUT}"
  done

  test_case "refuses to run without its arguments"

  # When/Then - calling it with none
  expect_needs_arguments report_helper_failure

  return 0
}

run_module_tests "reports" \
  test_exit_codes \
  test_held_releases \
  test_helper_failure
exit "$?"
