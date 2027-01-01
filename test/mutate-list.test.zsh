#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the mutation spot-check refuses a list with a mistake in it, and a
# change that no longer fits the code, before it tries anything.
#
# - Each test case runs the tool on a small fixture repo in a scratch folder.

typeset -gr REPO_ROOT="${0:A:h:h}"

# Order: these read REPO_ROOT, so they have to follow it.
typeset -gr FIXTURE_DIR="${REPO_ROOT}/test/fixtures/mutate/basic"
typeset -gr MUTATE_COMMAND="${REPO_ROOT}/scripts/mutate.zsh"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/mutate_helpers.zsh"

# Tests one change that can't be tried, with the message given.
test_bad_change() {
  if ((${#} != 5)); then
    print -r -- "test_bad_change needs a scenario, block, text, change and" \
      "message" >&2

    return 2
  fi

  test_case "${1}"

  # Given - a mutation the test catches, then the bad one
  copy_fixture
  add_mutation "bad one" "${2}" "${3}" "${4}" demo

  # When - running every mutation
  run_mutate "${PROBE_ROOT}"

  # Then - it fails before trying any, naming the bad one and why
  expect_run 1 "${5}"
  expect_contains "name" "error: bad one: can't be tried" "${MUTATE_OUTPUT}"
  expect_missing "other mutation" "killed" "${MUTATE_OUTPUT}"

  return 0
}

# Tests changes that no longer fit the code.
test_bad_changes() {
  describe "mutate.zsh, with a change that doesn't fit"
  test_bad_change "fails on text that isn't there" \
    is_big "return 7" "return 0" "its text is there 0 times"
  test_bad_change "fails on text only another function has" \
    is_big "% 2" "% 3" "its text is there 0 times"
  test_bad_change "fails on text that's there twice" \
    is_even "% 2" "% 3" "its text is there 2 times"
  test_bad_change "fails on text that's twice in one line" \
    BIG_FROM "e" "a" "its text is there 2 times"
  test_bad_change "fails on a function that isn't there" \
    is_bi "return 2" "return 0" "no function or constant named is_bi"
  test_bad_change "fails on a change that doesn't parse" \
    is_big "return 2" "((" "the changed file doesn't parse"

  return 0
}

# Tests one list with a mistake in it, with the message given.
test_bad_list() {
  if ((${#} < 3)); then
    print -r -- "test_bad_list needs a scenario, a message and lines" >&2

    return 2
  fi

  test_case "${1}"

  # Given - a list holding only the lines
  copy_fixture
  print -rl -- "${@[3,-1]}" > "${PROBE_ROOT}/test/mutations.txt"

  # When - checking it
  run_mutate "${PROBE_ROOT}" --check

  # Then - it fails and says why
  expect_run 1 "${2}"

  return 0
}

# Tests that a change can't be written outside the copy, through a link in it.
test_linked_folder() {
  describe "mutate.zsh, with a link in the repo"
  test_case "refuses a file reached through one"

  # Given - a lib folder that is really somewhere else
  copy_fixture
  mv -- "${PROBE_ROOT}/lib" "${PROBE_ROOT:h}/outside"
  ln -s "${PROBE_ROOT:h}/outside" "${PROBE_ROOT}/lib"

  # When - trying the mutation
  run_mutate "${PROBE_ROOT}"

  # Then - it fails before any change
  expect_run 1 "lib/demo.zsh is reached through a link"
  expect_missing "kills" "killed" "${MUTATE_OUTPUT}"

  return 0
}

# Tests mistakes in one mutation's fields.
test_list_mistakes() {
  local -a good_lines=("name: a" "in: is_big" "find: return 2"
    "with: return 1" "tests: demo")

  describe "mutate.zsh, reading a mutation"
  test_bad_list "fails on a list with no mutations" "lists no mutations" "# a"
  test_bad_list "fails on a line that isn't a field" "not a mutation's field" \
    "name a"
  test_bad_list "fails on an unknown field" "not a mutation's field: line: 3" \
    "line: 3"
  test_bad_list "fails on a missing field" "mutation a has no file:" \
    "${good_lines[@]}"
  test_bad_list "fails on a field given twice" "two lines starting name:" \
    "name: a" "name: b"
  test_bad_list "fails on a name used twice" "two mutations are named a" \
    "file: lib/demo.zsh" "${good_lines[@]}" "" "file: lib/demo.zsh" \
    "${good_lines[@]}"
  test_bad_list "fails on a file outside the code" "isn't in bin/" \
    "file: test/demo.test.zsh" "${good_lines[@]}"
  test_bad_list "fails on a path that leaves the copy" \
    "isn't in bin/" "file: lib/../../demo.zsh" "${good_lines[@]}"
  test_bad_list "fails on a file that isn't there" "no such file" \
    "file: lib/gone.zsh" "${good_lines[@]}"
  test_bad_list "fails on a change to the same text" "changes nothing" \
    "file: lib/demo.zsh" "${(@)good_lines/return 1/return 2}"
  test_bad_list "fails on tests that don't exist" \
    "no test file's name contains: gone" \
    "file: lib/demo.zsh" "${(@)good_lines/tests: demo/tests: gone}"

  return 0
}

# Tests that a missing list is an error, not an empty one.
test_missing_list() {
  describe "mutate.zsh, reading the list"
  test_case "fails when there's no list"

  # Given - the fixture without its list
  copy_fixture
  rm -- "${PROBE_ROOT}/test/mutations.txt"

  # When - checking it
  run_mutate "${PROBE_ROOT}" --check

  # Then - it fails, naming the file
  expect_run 1 "test/mutations.txt"

  return 0
}

# Runs every test and reports the totals.
main() {
  test_bad_changes
  test_linked_folder
  test_list_mistakes
  test_missing_list
  finish_checks "mutate list"

  return "$?"
}

# Removes the scratch folder however the run ends. zsh skips EXIT on a signal
# unless the signal's own trap exits.
trap 'remove_probe_root' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

main "$@"
exit "$?"
