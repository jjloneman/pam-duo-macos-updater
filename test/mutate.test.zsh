#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the mutation spot-check tells a caught change from an uncaught one,
# and that this repo's own list still applies.
#
# - It never tries this repo's mutations, which `pnpm mutate` does. Each other
#   test case runs the tool on a small fixture repo in a scratch folder.

typeset -gr REPO_ROOT="${0:A:h:h}"

# Order: these read REPO_ROOT, so they have to follow it.
typeset -gr FIXTURE_DIR="${REPO_ROOT}/test/fixtures/mutate/basic"
typeset -gr MUTATE_COMMAND="${REPO_ROOT}/scripts/mutate.zsh"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/mutate_helpers.zsh"

# Tests arguments the tool can't take.
test_arguments() {
  local bad_arguments

  describe "mutate.zsh, given arguments"
  test_case "refuses ones it can't take"

  # Given - the fixture
  copy_fixture

  for bad_arguments in "--unknown" "--check --check" "one two" "big -f"; do
    # When - running it with the arguments, split into words
    run_mutate "${PROBE_ROOT}" ${(s: :)bad_arguments}

    # Then - it exits 2 with the usage
    expect_equal "${bad_arguments}: status" "2" "${MUTATE_STATUS}"
    expect_contains "${bad_arguments}: usage" "usage:" "${MUTATE_OUTPUT}"
  done

  # When - giving an empty name
  run_mutate "${PROBE_ROOT}" ""

  # Then - it exits 2, rather than try every mutation
  expect_run 2 "usage:"

  return 0
}

# Tests picking mutations by part of their name.
test_choosing() {
  describe "mutate.zsh, given part of a name"
  test_case "tries only the mutations whose name holds the text"

  # Given - a second mutation, which no test catches
  copy_fixture
  add_mutation "two arguments" is_big "return 2" "return 1" demo

  # When - naming part of the first
  run_mutate "${PROBE_ROOT}" five

  # Then - only that one is tried
  expect_run 0 "1 of 1 mutations killed"

  # When - naming neither
  run_mutate "${PROBE_ROOT}" six

  # Then - it fails, as nothing was tried
  expect_run 1 "no mutation's name contains: six"

  return 0
}

# Tests that the list's own test is never what catches a mutation.
test_list_test_left_out() {
  describe "mutate.zsh, choosing tests"
  test_case "leaves out the list's own test"

  # Given - that test, which fails, and a change only it could catch
  copy_fixture
  print -rl -- "print -r -- 'not ok: list'" "exit 1" \
    > "${PROBE_ROOT}/test/mutate.test.zsh"
  add_mutation "two arguments" is_big "return 2" "return 1" m

  # When - trying it, with a filter that matches both tests
  run_mutate "${PROBE_ROOT}" two

  # Then - the change survives
  expect_run 1 "SURVIVED: two arguments"

  # Given - a filter that matches nothing else
  add_mutation "only list" is_big "return 2" "return 1" mutate

  # When - checking it
  run_mutate "${PROBE_ROOT}" --check only

  # Then - it counts as no test
  expect_run 1 "no test file's name contains: mutate"

  return 0
}

# Tests that no change is tried on a copy that still holds the last one.
test_put_back_failure() {
  describe "mutate.zsh, putting a file back"
  test_case "stops when it can't"

  # Given - a test that deletes the changed file's folder, then a mutation
  copy_fixture
  print -rl -- 'source "${0:A:h:h}/lib/demo.zsh"' "if is_big 4; then" \
    '  rm -r -- "${0:A:h:h}/lib"' "  print -r -- 'not ok: big'" "  exit 1" \
    "fi" > "${PROBE_ROOT}/test/demo.test.zsh"
  add_mutation "two arguments" is_big "return 2" "return 1" demo

  # When - trying both
  run_mutate "${PROBE_ROOT}"

  # Then - the run ends at the first
  expect_run 1 "error: big starts at five: could not change the copy"
  expect_missing "second mutation" "two arguments" "${MUTATE_OUTPUT}"
  expect_untouched

  return 0
}

# Tests that a test sees the change even through a relative path.
test_relative_path() {
  describe "mutate.zsh, running the tests"
  test_case "runs them from inside the copy"

  # Given - a test that loads the code from the current folder
  copy_fixture
  print -rl -- "source lib/demo.zsh" "if is_big 4; then" \
    "  print -r -- 'not ok: big'" "  exit 1" "fi" \
    > "${PROBE_ROOT}/test/demo.test.zsh"

  # When - trying the mutation
  run_mutate "${PROBE_ROOT}"

  # Then - the test reads the changed code
  expect_run 0 "1 of 1 mutations killed"

  return 0
}

# Tests that this repo's own list fits its code.
test_repo_list() {
  describe "test/mutations.txt"
  test_case "still applies to this repo"

  # Given - a scratch folder for the run
  copy_fixture

  # When - checking every mutation, without trying any
  run_mutate "${REPO_ROOT}" --check

  # Then - each one applies, parses and names a test file
  expect_run 0 "mutations apply"

  return 0
}

# Tests what each way a mutation can end is reported as.
test_results() {
  describe "mutate.zsh, trying mutations"
  test_case "passes when a check catches the change"

  # Given - the fixture, whose one mutation its test catches
  copy_fixture

  # When - trying it
  run_mutate "${PROBE_ROOT}"

  # Then - it's killed, with the check that caught it
  expect_run 0 "killed: big starts at five: 1 failed, first: is_big › refuses 4"
  expect_contains "total" "1 of 1 mutations killed" "${MUTATE_OUTPUT}"
  expect_untouched

  test_case "fails on one no test catches, even right after a kill"

  # Given - a second mutation of the same file, which no test notices
  add_mutation "two arguments" is_big "return 2" "return 1" demo

  # When - trying both
  run_mutate "${PROBE_ROOT}"

  # Then - the first change is gone by then, so the second survives
  expect_run 1 "SURVIVED: two arguments"
  expect_contains "total" "1 of 2 mutations killed" "${MUTATE_OUTPUT}"
  expect_untouched

  return 0
}

# Tests that a test file that can't run isn't taken for one that noticed.
test_silent_stop() {
  describe "mutate.zsh, when the tests can't run"
  test_case "fails when the tests stop with no failed check"

  # Given - a change that hides the function from the test
  copy_fixture
  add_mutation "no function" is_big "is_big()" "is_gone()" demo

  # When - trying it
  run_mutate "${PROBE_ROOT}" "no function"

  # Then - it's an error, not a kill
  expect_run 1 "error: no function: the tests stopped, but no check failed"
  expect_contains "total" "0 of 1 mutations killed" "${MUTATE_OUTPUT}"

  return 0
}

# Tests that a stopped run removes its scratch copy.
test_stop() {
  local -i mutate_pid mutate_status

  describe "mutate.zsh, when stopped"
  test_case "exits 143 on TERM, and leaves nothing behind"

  # Given - a run whose test waits until a marker says it started
  copy_fixture
  print -rl -- "print started > '${PROBE_ROOT:h}/started'" "sleep 1" \
    > "${PROBE_ROOT}/test/demo.test.zsh"
  (
    if cd "${PROBE_ROOT:?}"; then
      exec env TMPDIR="${PROBE_ROOT:h}/temp" /bin/zsh -f "${MUTATE_COMMAND}"
    fi
  ) > /dev/null 2>&1 &
  mutate_pid="$!"
  wait_for_file "${PROBE_ROOT:h}/started"

  # When - stopping it
  kill -TERM "${mutate_pid}"
  wait "${mutate_pid}"
  mutate_status="$?"

  # Then - it says it was stopped, and its copy is gone
  expect_equal "status" "143" "${mutate_status}"
  expect_untouched

  return 0
}

# Tests that tests failing already can't make a mutation look caught.
test_unchanged_failure() {
  describe "mutate.zsh, before any change"
  test_case "fails when the tests already do"

  # Given - a test that always fails a check
  copy_fixture
  print -rl -- "print -r -- 'not ok: always'" "exit 1" \
    > "${PROBE_ROOT}/test/demo.test.zsh"

  # When - trying the mutation
  run_mutate "${PROBE_ROOT}"

  # Then - it fails, and tries nothing
  expect_run 1 "error: the demo tests fail with nothing changed"
  expect_missing "kills" "killed" "${MUTATE_OUTPUT}"
  expect_untouched

  return 0
}

# Runs every test and reports the totals.
main() {
  test_arguments
  test_choosing
  test_list_test_left_out
  test_put_back_failure
  test_relative_path
  test_repo_list
  test_results
  test_silent_stop
  test_stop
  test_unchanged_failure
  finish_checks "mutate"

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
