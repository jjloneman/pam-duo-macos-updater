#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the newest release allowed is found, never an odd one, and that a list
# that can't be read is a failure.
#
# - test/release-targets.test.zsh has what's chosen from them.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What each releases URL sends back. A URL with nothing fails.
typeset -gA RELEASES_BY_URL=()

# The versions in the stand-in module, or none if it can't be read.
typeset -g module_duo="" module_openssl=""

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/release_helpers.zsh"
source "${LIB_DIR}/durations.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/releases.zsh"

# Stands in for the clock, leaving every other use of date alone.
date() {
  if [[ ${1} == +%s ]]; then
    print -r -- "${FAKE_NOW}"

    return 0
  fi

  command date "$@"

  return "$?"
}

# Stands in for `lib/downloads.zsh`, failing for a URL with nothing to send.
fetch_url() {
  local body="${RELEASES_BY_URL[${1%\?per_page=50}]:-}"

  if [[ -z ${body} ]]; then
    return 22
  fi

  print -r -- "${body}"

  return 0
}

# Stands in for `lib/pam_module.zsh`, whose versions the test sets itself.
read_module_versions() {
  if [[ -z ${module_openssl} ]]; then
    return 1
  fi

  return 0
}

# Tests Duo's list when it can't be used.
test_failed_duo_lookup() {
  describe "load_release_state, with no Duo releases"
  test_case "says when Duo has no stable releases"

  # Given - a list holding only a draft
  use_newer_releases
  RELEASES_BY_URL[${DUO_RELEASES_URL}]="$(releases_json \
    duo_unix-2.4.0@9@draft)"

  # When - loading
  call load_release_state "${FAKE_NOW}"

  # Then - it fails rather than reading as up to date
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "no matching releases" "${CALL_OUTPUT}"
  expect_equal "reason" "couldn't read duo_unix's releases from GitHub" \
    "${last_error}"

  test_case "refuses to run without its arguments"

  # When/Then - calling each function that takes any with none
  expect_needs_arguments load_duo_releases
  expect_needs_arguments load_openssl_releases
  expect_needs_arguments load_release_state
  expect_needs_arguments newer_version
  expect_needs_arguments release_fields

  return 0
}

# Tests a release list that can't be used.
test_failed_lookup() {
  describe "load_release_state, when it fails"
  test_case "stops when the module can't be read"

  # Given - no versions
  use_newer_releases
  typeset -g module_openssl=""

  # When/Then - loading fails
  call load_release_state "${FAKE_NOW}"
  expect_equal "status" "1" "${CALL_STATUS}"

  test_case "says when OpenSSL's releases can't be read"

  # Given - a server that fails for OpenSSL alone
  use_newer_releases
  RELEASES_BY_URL[${OPENSSL_RELEASES_URL}]=""

  # When - loading
  call load_release_state "${FAKE_NOW}"

  # Then - it fails, saying which
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "couldn't read OpenSSL's releases from GitHub" \
    "${last_error}"

  return 0
}

# Tests reading what's installed again, as after a wait.
test_installed_versions() {
  describe "load_installed_versions"
  test_case "reads the module again, and no release list"

  # Given - what was found before another run replaced the module
  use_newer_releases
  call load_release_state "${FAKE_NOW}"
  typeset -gA RELEASES_BY_URL=()
  typeset -g module_openssl="4.2.11"

  # When - reading it
  call load_installed_versions

  # Then - only what's installed changes
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "installed" "4.2.11 2.3.0" \
    "${installed_openssl} ${installed_duo}"
  expect_equal "latest" "4.2.11 2.4.0" "${latest_openssl} ${latest_duo}"

  return 0
}

# Tests what's read from the release lists.
test_release_state() {
  describe "load_release_state"
  test_case "finds the newest release, and the newest past the moratorium"

  # Given - releases out of order, with two other series, a draft, a prerelease
  # and a beta that mustn't count, and one exactly five days old
  use_newer_releases

  # When - loading them with today's cutoff
  call moratorium_cutoff
  expect_equal "cutoff" "$((FAKE_NOW - 5 * DAY_SECONDS))" "${CALL_OUTPUT}"
  call load_release_state "${CALL_OUTPUT}"

  # Then - every field is set, in this shell
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "installed" "4.2.9 2.3.0" \
    "${installed_openssl} ${installed_duo}"
  expect_equal "latest" "4.2.11 2.4.0" "${latest_openssl} ${latest_duo}"
  expect_equal "eligible" "4.2.10 2.3.0" "${eligible_openssl} ${eligible_duo}"
  expect_equal "published" \
    "$((FAKE_NOW - 2 * DAY_SECONDS)) $((FAKE_NOW - DAY_SECONDS))" \
    "${latest_openssl_published} ${latest_duo_published}"
  expect_equal "listed" "true true" "${openssl_listed} ${duo_listed}"

  test_case "says when an installed release is gone, or none is old enough"

  # Given - an installed version no list has, and a cutoff before every release
  typeset -g module_openssl="4.2.8"

  # When - loading them
  call load_release_state 0

  # Then - it isn't listed, and nothing is eligible
  expect_equal "listed" "false true" "${openssl_listed} ${duo_listed}"
  expect_equal "eligible" "none none" "${eligible_openssl} ${eligible_duo}"

  return 0
}

# Tests the warning before OpenSSL's series ends.
test_series_ending() {
  local -i ends_at

  describe "is_series_ending and warn_if_series_ending"

  # The end is midnight on 2031-05-09, but `date -j -f %F` fills in the time of
  # day it runs at, so the edge is only tested to within a day.
  ends_at="$(command date -j -f "%F %T" "${OPENSSL_SUPPORT_ENDS} 00:00:00" +%s)"

  test_case "says nothing until 90 days before"

  # Given - a day more than that to go
  typeset -gi FAKE_NOW=$((ends_at - 91 * DAY_SECONDS))

  # When - checking
  call warn_if_series_ending

  # Then - it's quiet
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  test_case "warns from then on"

  # Given - a day less than that to go
  typeset -gi FAKE_NOW=$((ends_at - 89 * DAY_SECONDS))

  # When - checking
  call warn_if_series_ending

  # Then - it names the series and the day, without failing
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_contains "output" "OpenSSL 4.2 support ends 2031-05-09" \
    "${CALL_OUTPUT}"

  return 0
}

# Tests answers from GitHub that aren't a list of releases.
test_unusable_answers() {
  describe "load_release_state, given something other than a list"
  test_case "says when the answer isn't JSON"

  # Given - a web page in place of OpenSSL's list
  use_newer_releases
  RELEASES_BY_URL[${OPENSSL_RELEASES_URL}]="<html>Bad gateway</html>"

  # When - loading
  call load_release_state "${FAKE_NOW}"

  # Then - it fails, saying which list it couldn't read
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "couldn't read OpenSSL's releases from GitHub" \
    "${last_error}"

  test_case "says when GitHub sends an object, as it does past its rate limit"

  # Given - one in place of Duo's list
  use_newer_releases
  RELEASES_BY_URL[${DUO_RELEASES_URL}]='{"message":"API rate limit exceeded",
    "documentation_url":"https://docs.test/rate-limits"}'

  # When - loading
  call load_release_state "${FAKE_NOW}"

  # Then - it fails, saying which list it couldn't read
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "couldn't read duo_unix's releases from GitHub" \
    "${last_error}"

  return 0
}

# Sets a module on 4.2.9 and 2.3.0, and releases newer than both.
use_newer_releases() {
  local duo_releases openssl_releases

  duo_releases="$(releases_json duo_unix-2.3.0@80 duo_unix-2.4.0@1)"
  openssl_releases="$(releases_json openssl-4.2.11@2 openssl-4.2.9@40 \
    openssl-4.2.10@5 openssl-3.5.20@30 openssl-4.3.0@30 \
    openssl-4.2.12@9@draft openssl-4.2.13@9@prerelease \
    openssl-4.2.14-beta1@9)"

  typeset -g module_openssl="4.2.9" module_duo="2.3.0"
  typeset -gA RELEASES_BY_URL=(
    "${OPENSSL_RELEASES_URL}" "${openssl_releases}"
    "${DUO_RELEASES_URL}" "${duo_releases}"
  )

  return 0
}

run_module_tests "releases" \
  test_failed_duo_lookup \
  test_failed_lookup \
  test_installed_versions \
  test_release_state \
  test_series_ending \
  test_unusable_answers
exit "$?"
