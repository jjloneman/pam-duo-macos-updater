#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves which problems `auto` and `status` count, and that none hides another.
#
# - test/unfinished-install.test.zsh has how an install that never finished is
#   told from one that's still running.

# The checks with a stand-in here, in the order they run.
typeset -gra CHECK_NAMES=(
  is_helper_current warn_if_unmonitored warn_if_series_ending
)

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What looks for an install in progress.
zmodload zsh/system

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/releases.zsh"
source "${LIB_DIR}/standing_problems.zsh"

# Runs a function, keeping only what it prints on stderr.
errors_only() {
  "$@" 2>&1 > /dev/null

  return "$?"
}

# Stands in for `lib/helper.zsh`.
is_helper_current() {
  report_step is_helper_current

  return "$?"
}

# Prints a stand-in's name, and fails if the test named it.
report_step() {
  print -r -- "${1}"
  succeeds "${1}"

  return "$?"
}

# Tests which Macs should have the module.
test_expected() {
  local sign

  describe "is_duo_expected"
  test_case "expects no module on a Mac that has never used Duo"

  # When/Then - there's no sign of it
  call is_duo_expected
  expect_equal "none" "1" "${CALL_STATUS}"

  test_case "takes the module, the job's plist or an install's marker as a sign"

  for sign in "${PAM_MODULE_PATH}" "${AGENT_PLIST}" "${SWAPPED_FLAG}"; do
    # Given - only that one
    : > "${sign}"

    # When/Then - it's enough
    call is_duo_expected
    expect_equal "${sign:t}" "0" "${CALL_STATUS}"
    rm -f -- "${sign}"
  done

  return 0
}

# Tests that every local check runs.
test_local_problems() {
  local problem

  describe "report_local_problems"
  test_case "succeeds when nothing is wrong"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  # When/Then - each check runs
  call report_local_problems
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "${(F)CHECK_NAMES}" "${CALL_OUTPUT}"

  test_case "fails for any one problem, and still runs the rest"

  for problem in "${CHECK_NAMES[@]}"; do
    # Given - that problem
    typeset -ga FAILING=("${problem}")

    # When/Then - it counts, and hides nothing
    call report_local_problems
    expect_equal "${problem}" "1" "${CALL_STATUS}"
    expect_equal "${problem}'s output" "${(F)CHECK_NAMES}" "${CALL_OUTPUT}"
  done

  return 0
}

# Tests the warning about a missing module.
test_missing_module() {
  describe "warn_if_module_missing"
  test_case "warns on stderr, and only when it's missing"

  # When/Then - there's none
  call errors_only warn_if_module_missing
  expect_equal "missing" "1" "${CALL_STATUS}"
  expect_contains "missing's output" "${PAM_MODULE_PATH} is missing" \
    "${CALL_OUTPUT}"

  # When/Then - there is one
  : > "${PAM_MODULE_PATH}"
  call warn_if_module_missing
  expect_equal "present" "0" "${CALL_STATUS}"
  expect_equal "present's output" "" "${CALL_OUTPUT}"

  return 0
}

# Tests two problems at once.
test_problems_together() {
  describe "report_local_problems, with several problems"
  test_case "counts a missing module and an unfinished install too"

  # Given - no module, and an install's marker
  : > "${SWAPPED_FLAG}"

  # When/Then - it says both, then runs the rest
  call report_local_problems
  expect_equal "both" "1" "${CALL_STATUS}"
  expect_equal "both's output" "WARNING: ${PAM_MODULE_PATH} is missing, so Duo \
can't be approving sudo
WARNING: an install didn't finish, so test sudo now
${(F)CHECK_NAMES}" "${CALL_OUTPUT}"

  return 0
}

# Tests the warning about releases that aren't listed.
test_removed_releases() {
  local listed
  local -A named_releases=(
    "false true" "OpenSSL 3.5.9"
    "true false" "duo_unix 2.3.0"
    "false false" "OpenSSL 3.5.9, duo_unix 2.3.0"
  )

  describe "warn_if_release_removed"
  test_case "says nothing while both are listed"

  # Given - both listed
  typeset -g installed_openssl="3.5.9" installed_duo="2.3.0"
  typeset -g openssl_listed=true duo_listed=true

  # When/Then - all is well
  call warn_if_release_removed
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  test_case "names only the ones that aren't"

  for listed in "${(@k)named_releases}"; do
    # Given - one or both gone
    typeset -g openssl_listed="${listed% *}" duo_listed="${listed#* }"

    # When/Then - it fails, on stderr
    call errors_only warn_if_release_removed
    expect_equal "${listed}" "1" "${CALL_STATUS}"
    expect_equal "${listed}'s output" "WARNING: a release in use is no longer \
listed, so it may have been pulled: ${named_releases[${listed}]}" \
      "${CALL_OUTPUT}"
  done

  return 0
}

# Stands in for `lib/releases.zsh`.
warn_if_series_ending() {
  report_step warn_if_series_ending

  return "$?"
}

# Stands in for `lib/launchd.zsh`.
warn_if_unmonitored() {
  report_step warn_if_unmonitored

  return "$?"
}

run_module_tests "standing problems" \
  test_expected \
  test_local_problems \
  test_missing_module \
  test_problems_together \
  test_removed_releases
exit "$?"
