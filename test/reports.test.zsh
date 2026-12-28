#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the reports say which releases are held, and how an install ended.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# The newest releases and targets, which `lib/releases.zsh` sets.
typeset -g latest_duo="" latest_openssl=""
typeset -g latest_duo_published=0 latest_openssl_published=0
typeset -g target_duo="" target_openssl=""

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/reports.zsh"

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

  # Then - each has the day its seven days are up
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" \
    "OpenSSL 3.5.11 is held by the 7-day moratorium until 2026-12-30.
duo_unix 2.4.0 is held by the 7-day moratorium until 2026-12-29." \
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
  local -A words_by_status=(
    2 "the install was refused, so nothing changed; see ${log_file}"
    3 "no Duo approval arrived, so the old module was restored"
    4 "the install was interrupted, so the old module was restored"
    5 "RESTORE FAILED: test sudo now, and see the playbook; log: ${log_file}"
    9 "the helper ended with status 9: test sudo; ${log_file}"
  )

  describe "report_helper_failure"
  test_case "gives each status its own words, then the end of the log"

  # Given - a log of seven lines
  print -rl -- log-{1..7} > "${log_file}"
  log_tail="$(print -rl -- log-{3..7})"

  for helper_status in "${(@k)words_by_status}"; do
    words="${words_by_status[${helper_status}]}"

    # When - reporting the status
    call report_helper_failure "${helper_status}" "${log_file}"

    # Then - it says what happened, with the last five lines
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
  test_held_releases \
  test_helper_failure
exit "$?"
