#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the targets only ever move forward, and either product can be updated
# without the other.
#
# - test/releases.test.zsh has how the releases they're chosen from are read.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/releases.zsh"

# Tests that targets never go backward.
test_choose_targets() {
  describe "choose_targets, describe_targets and is_update_ready"
  test_case "takes a newer release, and leaves what has none"

  # Given - one newer release past the moratorium
  typeset -g installed_openssl="3.5.9" eligible_openssl="3.5.10"
  typeset -g installed_duo="2.3.0" eligible_duo="none"

  # When - choosing
  call choose_targets

  # Then - only OpenSSL changes, and an update is ready
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "targets" "3.5.10 2.3.0" "${target_openssl} ${target_duo}"
  call describe_targets
  expect_equal "description" \
    "Ready: OpenSSL 3.5.9 -> 3.5.10, duo_unix 2.3.0 -> 2.3.0" "${CALL_OUTPUT}"
  call is_update_ready
  expect_equal "ready" "0" "${CALL_STATUS}"

  test_case "keeps an installed version that's newer than the releases"

  # Given - both installed versions ahead
  typeset -g installed_openssl="3.5.10" eligible_openssl="3.5.9"
  typeset -g installed_duo="2.10.0" eligible_duo="2.9.0"

  # When - choosing
  call choose_targets

  # Then - nothing changes
  expect_equal "targets" "3.5.10 2.10.0" "${target_openssl} ${target_duo}"
  call is_update_ready
  expect_equal "ready" "1" "${CALL_STATUS}"

  return 0
}

# Tests an update of Duo with nothing newer of OpenSSL.
test_duo_alone() {
  describe "choose_targets, describe_targets and is_update_ready, for Duo"
  test_case "is ready for a newer Duo release alone"

  # Given - one newer Duo release past the moratorium
  typeset -g installed_openssl="3.5.9" eligible_openssl="3.5.9"
  typeset -g installed_duo="2.3.0" eligible_duo="2.4.0"

  # When - choosing
  call choose_targets

  # Then - only Duo changes, and an update is ready
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "targets" "3.5.9 2.4.0" "${target_openssl} ${target_duo}"
  call describe_targets
  expect_equal "description" \
    "Ready: OpenSSL 3.5.9 -> 3.5.9, duo_unix 2.3.0 -> 2.4.0" "${CALL_OUTPUT}"
  call is_update_ready
  expect_equal "ready" "0" "${CALL_STATUS}"

  return 0
}

run_module_tests "release targets" \
  test_choose_targets \
  test_duo_alone
exit "$?"
