#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves what `update` runs, which problems make it fail, and that none of them
# stops an install.
#
# - Every other module is a stand-in that prints its name, so the output is the
#   order things ran in.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What the other modules set.
typeset -g build_dir="/build"
typeset -g installed_duo="2.3.0" installed_openssl="3.5.9"
typeset -g target_duo="2.3.0" target_openssl="3.5.10"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/update.zsh"

# Order: it stands in for what the module calls, so it follows it.
source "${0:A:h}/update_helpers.zsh"

# Tests `update` with a release to install.
test_ready_update() {
  describe "update_if_ready, with a release ready"
  test_case "installs a release that's ready, and fails when that does"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  # When/Then - it installs
  call update_if_ready
  expect_equal "ready" "0" "${CALL_STATUS}"
  expect_contains "ready's output" "today installed" "${CALL_OUTPUT}"

  # When/Then - the install or the lookup fails
  typeset -ga FAILING=(install_module)
  call update_if_ready
  expect_equal "install" "1" "${CALL_STATUS}"
  typeset -ga FAILING=(load_release_state)
  call update_if_ready
  expect_equal "lookup" "1" "${CALL_STATUS}"

  return 0
}

# Tests `update` with something already wrong.
test_standing_problems() {
  local problem

  describe "update_if_ready, with a standing problem"
  test_case "fails for it, once the rest is done"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  for problem in report_local_problems warn_if_release_removed; do
    # When/Then - nothing's ready
    typeset -ga FAILING=(is_update_ready "${problem}")
    call update_if_ready
    expect_equal "${problem}, up to date" "1" "${CALL_STATUS}"
    expect_contains "${problem}, up to date's output" "is up to date" \
      "${CALL_OUTPUT}"

    # When/Then - an update is installed first
    typeset -ga FAILING=("${problem}")
    call update_if_ready
    expect_equal "${problem}, installed" "1" "${CALL_STATUS}"
    expect_contains "${problem}, installed's output" "today installed" \
      "${CALL_OUTPUT}"
  done

  return 0
}

# Tests what `update` runs.
test_update() {
  describe "update_if_ready"
  test_case "does nothing on a Mac that doesn't use Duo"

  # When/Then - it's quiet, and that's no failure
  typeset -ga FAILING=(is_duo_expected)
  call update_if_ready
  expect_equal "unused" "0" "${CALL_STATUS}"
  expect_equal "unused's output" "" "${CALL_OUTPUT}"

  # When/Then - it does use it, so a missing module is a problem
  typeset -ga FAILING=(report_local_problems)
  call update_if_ready
  expect_equal "missing" "1" "${CALL_STATUS}"
  expect_equal "missing's output" "report_local_problems" "${CALL_OUTPUT}"

  test_case "says so when the module is up to date"

  # Given - a module, and nothing ready
  : > "${PAM_MODULE_PATH}"
  typeset -ga FAILING=(is_update_ready)

  # When/Then - it stops there
  call update_if_ready
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "report_local_problems
load 12345
choose_targets
held releases
warn_if_release_removed
Duo module is up to date: OpenSSL 3.5.9, duo_unix 2.3.0" "${CALL_OUTPUT}"

  return 0
}

run_module_tests "auto" \
  test_ready_update \
  test_standing_problems \
  test_update
exit "$?"
