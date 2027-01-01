#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves a module's versions are read from its strings, or refused when they
# can't be told for sure.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/pam_module.zsh"

# Tests modules that don't give one Duo version.
test_unclear_duo_version() {
  describe "read_module_versions, when it can't tell Duo's"
  test_case "refuses a module with no Duo version"

  # Given - a module with bare versions, but none named as Duo's
  write_module "OpenSSL 3.5.9 29 Sep 2026" "3.5.9" "8.4.0"

  # When - reading it
  call read_module_versions "${PAM_MODULE_PATH}"

  # Then - it fails rather than taking another for Duo's
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" \
    "expected one duo_unix version in ${PAM_MODULE_PATH}, found: none" \
    "${last_error}"

  test_case "refuses a version it can't compare"

  # Given - a module built from something other than a release
  write_module "OpenSSL 3.5.9 29 Sep 2026" "pam_duo/2.3.0-rc1"

  # When/Then - it fails, as above
  call read_module_versions "${PAM_MODULE_PATH}"
  expect_equal "prerelease" "1" "${CALL_STATUS}"

  return 0
}

# Tests modules that don't give one OpenSSL version.
test_unclear_openssl_version() {
  describe "read_module_versions, when it can't tell OpenSSL's"
  test_case "refuses a module with no OpenSSL version"

  # Given - a module holding only Duo's
  write_module "pam_duo/2.3.0"

  # When - reading it
  call read_module_versions "${PAM_MODULE_PATH}"

  # Then - it fails, having found none
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" \
    "expected one OpenSSL version in ${PAM_MODULE_PATH}, found: none" \
    "${last_error}"

  test_case "refuses a module with two OpenSSL versions"

  # Given - a module holding two
  write_module "OpenSSL 3.5.8 1 Jul 2026" "OpenSSL 3.5.9 29 Sep 2026" \
    "pam_duo/2.3.0"

  # When - reading it
  call read_module_versions "${PAM_MODULE_PATH}"

  # Then - it fails, naming both
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "reason" "found: 3.5.8 3.5.9" "${last_error}"

  return 0
}

# Tests what no version can be read from.
test_unreadable_module() {
  describe "read_module_versions, with nothing to read"
  test_case "refuses a module it can't read"

  # When - reading a missing file
  call read_module_versions "${SANDBOX}/missing.so"

  # Then - it fails, naming the file
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "couldn't read ${SANDBOX}/missing.so" "${last_error}"

  test_case "refuses to run without its arguments"

  # When/Then - calling each function with none
  expect_needs_arguments list_duo_versions
  expect_needs_arguments list_openssl_versions
  expect_needs_arguments read_module_versions

  return 0
}

# Tests a module that holds one of each version.
test_versions() {
  describe "read_module_versions"
  test_case "finds both versions, however often each appears"

  # Given - a module like the real one, among other strings
  write_module "OpenSSL 3.5.9 29 Sep 2026" "3.5.9" "2.3.0" "pam_duo/2.3.0" \
    "pam_duo/2.3.0" "OpenSSL 3.5.9 29 Sep 2026" "1.2.3.4"

  # When - reading it
  call read_module_versions "${PAM_MODULE_PATH}"

  # Then - each is set, in this shell
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "OpenSSL" "3.5.9" "${module_openssl}"
  expect_equal "Duo" "2.3.0" "${module_duo}"

  test_case "isn't confused by another library's version"

  # Given - a module with one, whose Duo version is the same as OpenSSL's
  write_module "OpenSSL 3.5.9 29 Sep 2026" "3.5.9" "8.4.0" "pam_duo/3.5.9"

  # When - reading it
  call read_module_versions "${PAM_MODULE_PATH}"

  # Then - it's found by its name
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "Duo" "3.5.9" "${module_duo}"

  return 0
}

# Writes a stand-in module holding each string given.
write_module() {
  print -rl -- "$@" > "${PAM_MODULE_PATH}"

  return 0
}

run_module_tests "pam_module" \
  test_unclear_duo_version \
  test_unclear_openssl_version \
  test_unreadable_module \
  test_versions
exit "$?"
