#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the newest release allowed is chosen, and never an older or odd one.

# How long a day lasts, in seconds.
typeset -gri DAY_SECONDS=86400

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What each releases URL sends back. A URL with nothing fails.
typeset -gA RELEASES_BY_URL=()

# The versions in the stand-in module, or none if it can't be read.
typeset -g module_duo="" module_openssl=""

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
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

# Prints a releases list, from words like `openssl-3.5.9@40`, the days since
# each was published, with `@40@draft` or `@40@prerelease` for one that isn't
# a full release.
releases_json() {
  local published release_flag release_word
  local -a release_parts releases

  for release_word in "$@"; do
    release_parts=("${(@s:@:)release_word}")
    published="$(command date -u -r \
      "$((FAKE_NOW - release_parts[2] * DAY_SECONDS))" +%FT%TZ)"
    release_flag="${release_parts[3]:-latest}"
    releases+=('{"tag_name":"'"${release_parts[1]}"'","published_at":"'"\
${published}"'","draft":false,"prerelease":false,"'"${release_flag}"'":true}')
  done

  print -r -- "[${(j:,:)releases}]"

  return 0
}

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

# Tests what's read from the release lists.
test_release_state() {
  describe "load_release_state"
  test_case "finds the newest release, and the newest past the moratorium"

  # Given - releases out of order, with another series, a draft, a prerelease
  # and a beta that mustn't count, and one exactly seven days old
  use_newer_releases

  # When - loading them with today's cutoff
  call moratorium_cutoff
  expect_equal "cutoff" "$((FAKE_NOW - 7 * DAY_SECONDS))" "${CALL_OUTPUT}"
  call load_release_state "${CALL_OUTPUT}"

  # Then - every field is set, in this shell
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "installed" "3.5.9 2.3.0" \
    "${installed_openssl} ${installed_duo}"
  expect_equal "latest" "3.5.11 2.4.0" "${latest_openssl} ${latest_duo}"
  expect_equal "eligible" "3.5.10 2.3.0" "${eligible_openssl} ${eligible_duo}"
  expect_equal "published" \
    "$((FAKE_NOW - 2 * DAY_SECONDS)) $((FAKE_NOW - DAY_SECONDS))" \
    "${latest_openssl_published} ${latest_duo_published}"
  expect_equal "listed" "true true" "${openssl_listed} ${duo_listed}"

  test_case "says when an installed release is gone, or none is old enough"

  # Given - an installed version no list has, and a cutoff before every release
  typeset -g module_openssl="3.5.8"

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

  # The end is midnight on 2030-04-08, but `date -j -f %F` fills in the time of
  # day it runs at, so the edge is only tested to within a day.
  ends_at="$(command date -j -f "%F %T" "${OPENSSL_SUPPORT_ENDS} 00:00:00" +%s)"

  test_case "says nothing until 180 days before"

  # Given - a day more than that to go
  typeset -gi FAKE_NOW=$((ends_at - 181 * DAY_SECONDS))

  # When - checking
  call warn_if_series_ending

  # Then - it's quiet
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  test_case "warns from then on"

  # Given - a day less than that to go
  typeset -gi FAKE_NOW=$((ends_at - 179 * DAY_SECONDS))

  # When - checking
  call warn_if_series_ending

  # Then - it names the series and the day, without failing
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_contains "output" "OpenSSL 3.5 support ends 2030-04-08" \
    "${CALL_OUTPUT}"

  return 0
}

# Sets a module on 3.5.9 and 2.3.0, and releases newer than both.
use_newer_releases() {
  local duo_releases openssl_releases

  duo_releases="$(releases_json duo_unix-2.3.0@80 duo_unix-2.4.0@1)"
  openssl_releases="$(releases_json openssl-3.5.11@2 openssl-3.5.9@40 \
    openssl-3.5.10@7 openssl-3.6.0@30 openssl-3.5.12@9@draft \
    openssl-3.5.13@9@prerelease openssl-3.5.14-beta1@9)"

  typeset -g module_openssl="3.5.9" module_duo="2.3.0"
  typeset -gA RELEASES_BY_URL=(
    "${OPENSSL_RELEASES_URL}" "${openssl_releases}"
    "${DUO_RELEASES_URL}" "${duo_releases}"
  )

  return 0
}

run_module_tests "releases" \
  test_choose_targets \
  test_failed_duo_lookup \
  test_failed_lookup \
  test_release_state \
  test_series_ending
exit "$?"
