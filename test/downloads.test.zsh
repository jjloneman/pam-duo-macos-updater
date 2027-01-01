#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves nothing is kept or trusted unless its checksum could be checked.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What the stand-in brew says about OpenSSL.
typeset -g BREW_CHECKSUM="" BREW_VERSION=""

# What the stand-in curl sends back, and returns.
typeset -g CURL_BODY=""
typeset -gi CURL_STATUS=0

# A checksum in the right form, and another.
typeset -gr GOOD_CHECKSUM="${(l:64::a:):-}"
typeset -gr OTHER_CHECKSUM="${(l:64::b:):-}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/downloads.zsh"
source "${LIB_DIR}/logging.zsh"

# Stands in for Homebrew.
brew() {
  print -r -- '{"formulae":[{"versions":{"stable":"'"${BREW_VERSION}"'"},' \
    '"urls":{"stable":{"checksum":"'"${BREW_CHECKSUM}"'"}}}]}'

  return 0
}

# Stands in for curl, writing to `-o`'s file if there is one.
curl() {
  local -i output_index="${@[(ie)-o]}"

  print -r -- "$*" >> "${SANDBOX}/curl.log"

  if ((CURL_STATUS != 0)); then
    return "${CURL_STATUS}"
  fi

  if ((output_index < ${#})); then
    print -r -- "${CURL_BODY}" > "${@[output_index + 1]}"
  else
    print -r -- "${CURL_BODY}"
  fi

  return 0
}

# Tests a download that's kept only when its checksum matches.
test_download() {
  local body_checksum
  local tarball="${SANDBOX}/release.tar.gz"

  describe "download_verified"
  test_case "keeps a file whose checksum matches"

  # Given - a server, and the checksum of what it sends
  typeset -g CURL_BODY="release" CURL_STATUS=0
  body_checksum="$(print -r -- "release" | shasum -a 256)"

  # When - downloading it
  call download_verified "https://x.test/r" "${body_checksum%% *}" "${tarball}"

  # Then - the file is there
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "file" "release" "$(read_if_present "${tarball}")"
  expect_equal "request" \
    "-fsSL --retry 2 --max-time 33 -o ${tarball} https://x.test/r" \
    "$(< "${SANDBOX}/curl.log")"

  test_case "deletes a file whose checksum differs"

  # When - downloading it against another checksum
  call download_verified "https://x.test/r" "${GOOD_CHECKSUM}" "${tarball}"

  # Then - it's gone, and both checksums are named
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "file" "" "$(read_if_present "${tarball}")"
  expect_equal "reason" "checksum mismatch for https://x.test/r: expected \
${GOOD_CHECKSUM}, got ${body_checksum%% *}" "${last_error}"

  return 0
}

# Tests finding Duo's checksum on its page.
test_duo_checksum() {
  describe "fetch_duo_checksum"
  test_case "takes the checksum beside the exact version"

  # Given - a page that also lists near misses, and the version twice
  typeset -gi CURL_STATUS=0
  typeset -g CURL_BODY="${OTHER_CHECKSUM}  duo_unix-2x3.0.tar.gz
${OTHER_CHECKSUM}  duo_unix-2.3.0.1.tar.gz
<li>${GOOD_CHECKSUM}  duo_unix-2.3.0.tar.gz</li>
<li>${GOOD_CHECKSUM}  duo_unix-2.3.0.tar.gz</li>"

  # When - looking up a version
  call fetch_duo_checksum 2.3.0

  # Then - it prints that version's
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "checksum" "${GOOD_CHECKSUM}" "${CALL_OUTPUT}"

  test_case "fails when the page doesn't list the version"

  # When - looking up another
  call fetch_duo_checksum 2.4.0

  # Then - it fails rather than guessing
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "Duo's page lists no checksum for duo_unix 2.4.0" \
    "${last_error}"

  return 0
}

# Tests Duo's page when it can't be reached.
test_duo_page_failure() {
  describe "fetch_duo_checksum, with no page"
  test_case "fails when the page can't be read"

  # Given - a server that answers with an error
  typeset -gi CURL_STATUS=22

  # When - looking up a version
  call fetch_duo_checksum 2.3.0

  # Then - it fails, naming the page
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "reason" "${DUO_CHECKSUMS_URL}" "${last_error}"

  return 0
}

# Tests a download that never arrives, or can't be checked.
test_failed_download() {
  local tarball="${SANDBOX}/release.tar.gz"

  describe "download_verified, when it fails"
  test_case "fails when the file can't be read back"

  # Given - a server that answers
  typeset -g CURL_BODY="release" CURL_STATUS=0

  # When - downloading to a place the checksum can't be read from
  call download_verified "https://x.test/r" "${GOOD_CHECKSUM}" /dev/null/x

  # Then - it fails, saying which file
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "couldn't read /dev/null/x" "${CALL_OUTPUT}"

  test_case "fails when the download does"

  # Given - a server that answers with an error
  typeset -gi CURL_STATUS=22

  # When - downloading
  call download_verified "https://x.test/r" "${GOOD_CHECKSUM}" "${tarball}"

  # Then - it fails, naming the URL
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "couldn't download https://x.test/r" "${last_error}"

  return 0
}

# Tests comparing OpenSSL's checksum with Homebrew's.
test_homebrew_checksum() {
  describe "fetch_openssl_checksum, with Homebrew on the same version"
  test_case "accepts a Homebrew that agrees"

  # Given - the same checksum from both
  use_release openssl-3.5.9.tar.gz "sha256:${GOOD_CHECKSUM}"
  typeset -g BREW_VERSION="3.5.9" BREW_CHECKSUM="${GOOD_CHECKSUM}"

  # When - looking up the version
  call fetch_openssl_checksum 3.5.9

  # Then - it prints it
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "checksum" "${GOOD_CHECKSUM}" "${CALL_OUTPUT}"

  test_case "stops when Homebrew has the same version but not the checksum"

  # Given - a Homebrew that disagrees
  typeset -g BREW_VERSION="3.5.9" BREW_CHECKSUM="${OTHER_CHECKSUM}"

  # When - looking up the version
  call fetch_openssl_checksum 3.5.9

  # Then - it fails, and prints neither
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "reason" "differ between GitHub and Homebrew" "${last_error}"
  expect_missing "checksum" "${GOOD_CHECKSUM}" "${CALL_OUTPUT}"

  return 0
}

# Tests finding OpenSSL's checksum on GitHub.
test_openssl_checksum() {
  describe "fetch_openssl_checksum"
  test_case "takes GitHub's when Homebrew has nothing to compare"

  # Given - GitHub's digest, and a Homebrew on a version that starts the same
  use_release openssl-3.5.9.tar.gz "sha256:${GOOD_CHECKSUM}"
  typeset -g BREW_VERSION="3.5.90" BREW_CHECKSUM="${OTHER_CHECKSUM}"

  # When - looking up the version
  call fetch_openssl_checksum 3.5.9

  # Then - it prints GitHub's
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "checksum" "${GOOD_CHECKSUM}" "${CALL_OUTPUT}"

  # And - it asked about that release
  expect_equal "request" "-fsSL --retry 2 --max-time 22 \
${OPENSSL_RELEASES_URL}/tags/openssl-3.5.9" "$(< "${SANDBOX}/curl.log")"

  return 0
}

# Tests an OpenSSL release whose checksum can't be found.
test_openssl_checksum_missing() {
  describe "fetch_openssl_checksum, with no checksum"
  test_case "fails when GitHub lists none for the tarball"

  # Given - a release holding only another file
  use_release other.tar.gz "sha256:${GOOD_CHECKSUM}"

  # When - looking up the version
  call fetch_openssl_checksum 3.5.9

  # Then - it fails rather than guessing
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "GitHub lists no checksum for OpenSSL 3.5.9" \
    "${last_error}"

  test_case "fails when the release can't be read"

  # Given - a server that answers with an error
  typeset -gi CURL_STATUS=22

  # When - looking up the version
  call fetch_openssl_checksum 3.5.9

  # Then - it fails, naming the version
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "reason" "couldn't read OpenSSL 3.5.9" "${last_error}"

  test_case "refuses to run without its arguments"

  # When/Then - calling each function in the module with none
  expect_needs_arguments download_verified
  expect_needs_arguments fetch_duo_checksum
  expect_needs_arguments fetch_openssl_checksum
  expect_needs_arguments fetch_releases
  expect_needs_arguments fetch_url
  expect_needs_arguments read_openssl_digest
  expect_needs_arguments sha256_of

  return 0
}

# Sets a server that sends a GitHub release holding one file.
use_release() {
  if ((${#} != 2)); then
    print -r -- "use_release needs a file name and a digest" >&2

    return 2
  fi

  typeset -gi CURL_STATUS=0
  typeset -g CURL_BODY='{"assets":[{"name":"'"${1}"'","digest":"'"${2}"'"}]}'

  return 0
}

run_module_tests "downloads" \
  test_download \
  test_duo_checksum \
  test_duo_page_failure \
  test_failed_download \
  test_homebrew_checksum \
  test_openssl_checksum \
  test_openssl_checksum_missing
exit "$?"
