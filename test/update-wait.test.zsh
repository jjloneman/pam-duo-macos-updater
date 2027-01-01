#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves what an update does when another run installed the release while it
# waited for the lock.
#
# - test/update.test.zsh has an update that didn't wait, and test/lock.test.zsh
#   has the wait itself.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What the other modules set.
typeset -g build_dir="/build"
typeset -g installed_duo="2.3.0" installed_openssl="3.5.10"
typeset -g target_duo="2.3.0" target_openssl="3.5.10"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/update.zsh"

# Order: it stands in for what the module calls, so it follows it.
source "${0:A:h}/update_helpers.zsh"

# Tests an update the other run has already made.
test_nothing_left() {
  local OTHER_RUN=installs subcommand

  describe "build_or_rebuild, when another run installed it first"
  test_case "stops before building, and says so"

  for subcommand in build rebuild; do
    # Given - a module, and an alert the other run would have cleared itself
    : > "${PAM_MODULE_PATH}"
    : > "${STATE_DIR}/alerted-update-ready-1"
    typeset -ga FAILING=()

    # When - running it
    call build_or_rebuild "${subcommand}" false false

    # Then - it isn't a failure, and nothing was built or cleared
    expect_equal "${subcommand}" "0" "${CALL_STATUS}"
    expect_contains "${subcommand}'s output" "take_lock 12
load_installed_versions
choose_targets
Nothing left to do: another run installed OpenSSL 3.5.10, duo_unix 2.3.0." \
      "${CALL_OUTPUT}"
    expect_missing "${subcommand}'s build" "build /log" "${CALL_OUTPUT}"
    expect_missing "${subcommand}'s log" "today installed" "${CALL_OUTPUT}"
    expect_equal "${subcommand}'s alert" "alerted-update-ready-1" \
      "$(print -r -- "${STATE_DIR}"/*(N:t))"

    # When/Then - it builds all the same when told to
    typeset -ga FAILING=()
    call build_or_rebuild "${subcommand}" false true
    expect_contains "${subcommand} --reinstall" "build /log" "${CALL_OUTPUT}"
  done

  return 0
}

# Tests an update the other run didn't finish.
test_unfinished_install() {
  local OTHER_RUN=installs

  describe "build_or_rebuild, when another run's install never finished"
  test_case "fails, as the module in place isn't proven"

  # Given - a module, and that install's marker
  : > "${PAM_MODULE_PATH}"
  : > "${SWAPPED_FLAG}"

  # When - rebuilding
  call build_or_rebuild rebuild false false

  # Then - it says what to do, and never that there's nothing left
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "another run installed OpenSSL 3.5.10, duo_unix 2.3.0, \
but didn't finish: run pam-duo-macos-updater status, then test sudo" \
    "${last_error}"
  expect_missing "output" "Nothing left" "${CALL_OUTPUT}"

  return 0
}

# Tests that `update` keeps its other warnings.
test_unmonitored_update() {
  local OTHER_RUN=installs

  describe "update_if_ready, when another run installed it first"
  test_case "succeeds, unless the daily job isn't watching"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  # When/Then - the job is fine
  call update_if_ready
  expect_equal "watched" "0" "${CALL_STATUS}"

  # When/Then - the job isn't
  typeset -ga FAILING=(warn_if_unmonitored)
  call update_if_ready
  expect_equal "unwatched" "1" "${CALL_STATUS}"
  expect_contains "unwatched's output" "Nothing left to do" "${CALL_OUTPUT}"

  return 0
}

run_module_tests "update wait" \
  test_nothing_left \
  test_unfinished_install \
  test_unmonitored_update
exit "$?"
