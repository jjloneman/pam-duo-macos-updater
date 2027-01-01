#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves enough pages of releases are read to reach the installed one, and no
# more.
#
# - A page holds 2 releases here, and at most 3 pages are read.
#
# - test/releases.test.zsh has what's read from a list that fits on one page.

# What a page holds when it isn't a list, as GitHub sends with an error.
typeset -gr ERROR_BODY='{"message":"API rate limit exceeded"}'

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What each page sends back, in order. One with nothing fails.
typeset -ga PAGES=()

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/release_helpers.zsh"
source "${LIB_DIR}/downloads.zsh"
source "${LIB_DIR}/durations.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/releases.zsh"

# Stands in for curl, recording each page asked for.
#
# - As on GitHub, a URL that names no page gets the first.
curl() {
  local url="${@[-1]}"
  local page="${${url#"${OPENSSL_RELEASES_URL}"\?per_page=2}#&page=}"

  page="${page:-1}"
  record_call "${page}"

  if [[ -z ${PAGES[${page}]:-} ]]; then
    return 22
  fi

  print -r -- "${PAGES[${page}]}"

  return 0
}

# Sets what each page sends back, each given as its releases in one word.
fill_pages() {
  local page_json page_words
  local -a filled_pages

  for page_words in "$@"; do
    page_json="$(releases_json "${(@s: :)page_words}")"
    filled_pages+=("${page_json}")
  done

  typeset -ga PAGES=("${filled_pages[@]}")

  return 0
}

# Loads OpenSSL's releases with a version installed, and small pages.
load_pages() {
  if ((${#} != 1)); then
    print -r -- "load_pages needs the installed version" >&2

    return 2
  fi

  typeset -g RELEASES_PER_PAGE=2 MAX_RELEASE_PAGES=3
  typeset -g installed_openssl="${1}"
  rm -f -- "${SANDBOX}/calls"
  call load_openssl_releases "${FAKE_NOW}"

  return 0
}

# Tests pages that can't be used.
test_failed_pages() {
  local second_page

  describe "load_openssl_releases, when a later page is bad"
  test_case "fails rather than judge part of the list"

  for second_page in "" "${ERROR_BODY}" "not json"; do
    # Given - a first page that's fine, and a second that isn't
    fill_pages "openssl-4.2.12@10 openssl-4.1.9@11"
    typeset -ga PAGES=("${PAGES[1]}" "${second_page}")

    # When/Then - loading fails, and reads no further
    load_pages 4.2.10
    expect_equal "'${second_page}', status" "1" "${CALL_STATUS}"
    expect_equal "'${second_page}', reason" \
      "couldn't read OpenSSL's releases from GitHub" "${last_error}"
    expect_equal "'${second_page}', pages" $'1\n2' "$(read_calls)"
  done

  return 0
}

# Tests a list with more pages than are ever read.
test_page_limit() {
  describe "load_openssl_releases, with too many pages"
  test_case "fails rather than call the installed release gone"

  # Given - full pages that never list what's installed
  fill_pages "openssl-4.2.12@10 openssl-4.1.9@11" \
    "openssl-4.2.11@20 openssl-4.1.8@21" "openssl-4.1.7@30 openssl-4.1.6@31" \
    openssl-4.2.10@40

  # When - loading
  load_pages 4.2.10

  # Then - it stops at the limit, and says why
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "pages" $'1\n2\n3' "$(read_calls)"
  expect_contains "reason" "openssl-4.2.10 isn't in the newest 6 releases" \
    "${CALL_OUTPUT}"

  return 0
}

# Tests how many pages are read.
test_pages() {
  describe "load_openssl_releases, with more than one page"
  test_case "reads on until the installed release"

  # Given - a first page with none of the series, then one with what's installed
  fill_pages "openssl-4.1.9@1 openssl-4.1.8@2" \
    "openssl-4.2.12@10 openssl-4.2.11@20" "openssl-4.2.10@30 openssl-4.1.7@31" \
    openssl-4.2.9@40

  # When - loading
  load_pages 4.2.10

  # Then - it's found, and nothing older was asked for
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "latest" "4.2.12" "${latest_openssl}"
  expect_equal "listed" "true" "${openssl_listed}"
  expect_equal "pages" $'1\n2\n3' "$(read_calls)"

  test_case "asks for one page when that lists it"

  # When/Then - only the page with what's installed is read
  fill_pages "openssl-4.2.12@10 openssl-4.2.11@20" openssl-4.2.9@40
  load_pages 4.2.11
  expect_equal "one page" "1" "$(read_calls)"
  expect_equal "one page, listed" "true" "${openssl_listed}"

  test_case "stops at the last page when the installed release is gone"

  # When/Then - it's reported as gone, as the second page isn't full
  load_pages 4.2.10
  expect_equal "gone, status" "0" "${CALL_STATUS}"
  expect_equal "gone, listed" "false" "${openssl_listed}"
  expect_equal "gone, pages" $'1\n2' "$(read_calls)"

  return 0
}

run_module_tests "release pages" \
  test_failed_pages \
  test_page_limit \
  test_pages
exit "$?"
