#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the test runner reports each file, and stops them when interrupted.
#
# - Each test case writes small test files to a scratch folder and runs the
#   runner on them by name.

typeset -gr REPO_ROOT="${0:A:h:h}"

# Order: this reads REPO_ROOT, so it has to follow it.
typeset -gr TEST_RUNNER="${REPO_ROOT}/scripts/test.zsh"

typeset -g PROBE_ROOT=""
typeset -g RUNNER_OUTPUT=""
typeset -gi RUNNER_STATUS=0

source "${0:A:h}/helpers.zsh"

# Runs the runner on the named test files, keeping its output and status.
run_runner() {
  local runner_output
  local -i runner_status

  runner_output="$(/bin/zsh -f "${TEST_RUNNER}" "$@" 2>&1)"
  runner_status="$?"
  typeset -g RUNNER_OUTPUT="${runner_output}"
  typeset -gi RUNNER_STATUS="${runner_status}"

  return 0
}

# Tests that a test file whose log can't be read or printed fails, rather than
# passing with its output and any warning in it lost.
test_lost_log() {
  local runner_errors temp_dir="${PROBE_ROOT}/lost-log"
  local -i runner_status

  describe "scripts/test.zsh, reading a test file's log"
  test_case "fails a test file whose log is gone"

  # Given - a passing test file that removes its own log
  mkdir -p -- "${temp_dir}"
  print -r -- "rm -f -- '${temp_dir}'/test-logs.*/1.log" \
    > "${PROBE_ROOT}/lost.test.zsh"

  # When - running it
  TMPDIR="${temp_dir}" run_runner "${PROBE_ROOT}/lost.test.zsh"

  # Then - the run fails, naming the file and why
  expect_equal "status" "1" "${RUNNER_STATUS}"
  expect_contains "failing file" "lost.test.zsh failed" "${RUNNER_OUTPUT}"
  expect_contains "reason" "could not read the output of lost.test.zsh" \
    "${RUNNER_OUTPUT}"

  test_case "fails a test file whose output can't be printed"

  # Given - a passing test file that prints a line
  print -r -- "print hello" > "${PROBE_ROOT}/unprinted.test.zsh"

  # When - running it with stdout closed
  runner_errors="$(/bin/zsh -f "${TEST_RUNNER}" \
    "${PROBE_ROOT}/unprinted.test.zsh" 2>&1 >&-)"
  runner_status="$?"

  # Then - the run fails, saying why
  expect_equal "status" "1" "${runner_status}"
  expect_contains "reason" "could not print the output of unprinted.test.zsh" \
    "${runner_errors}"

  return 0
}

# Tests that stdout and stderr lines keep the order they were written in.
#
# - It writes 10 pairs, as a copied stderr got 2 pairs right once in 200 runs,
#   and 10 pairs never.
test_output_order() {
  local pair
  local -a expected_lines=() test_lines=()

  describe "scripts/test.zsh, printing a test file's output"
  test_case "keeps stdout and stderr lines in the order written"

  # Given - a test file that writes to stdout and stderr in turn
  for pair in {1..10}; do
    expected_lines+=("out ${pair}" "err ${pair}")
    test_lines+=("print out ${pair}" "print err ${pair} >&2")
  done

  print -rl -- "${test_lines[@]}" > "${PROBE_ROOT}/order.test.zsh"

  # When - running it
  run_runner "${PROBE_ROOT}/order.test.zsh"

  # Then - each error line follows the line written before it
  expect_equal "output" "${(F)expected_lines}" "${RUNNER_OUTPUT}"

  return 0
}

# Tests what the runner prints and returns for each test file.
test_results() {
  describe "scripts/test.zsh, running test files"
  test_case "fails the run, naming only the failing file"

  # Given - one passing and one failing test file
  print -r -- "print -r -- ok" > "${PROBE_ROOT}/pass.test.zsh"
  print -r -- "exit 1" > "${PROBE_ROOT}/fail.test.zsh"

  # When - running both
  run_runner "${PROBE_ROOT}/pass.test.zsh" "${PROBE_ROOT}/fail.test.zsh"

  # Then - the run fails, and names the failing file alone
  expect_equal "status" "1" "${RUNNER_STATUS}"
  expect_contains "failing file" "fail.test.zsh failed" "${RUNNER_OUTPUT}"
  expect_missing "passing file" "pass.test.zsh failed" "${RUNNER_OUTPUT}"

  test_case "prints each file's stdout and stderr"

  # Given - a test file writing to both
  print -r -- "print -r -- out-line; print -r -- err-line >&2" \
    > "${PROBE_ROOT}/streams.test.zsh"

  # When - running it
  run_runner "${PROBE_ROOT}/streams.test.zsh"

  # Then - both lines are printed
  expect_contains "stdout" "out-line" "${RUNNER_OUTPUT}"
  expect_contains "stderr" "err-line" "${RUNNER_OUTPUT}"

  return 0
}

# Tests that test files get signals as they would outside the runner.
test_signals() {
  describe "scripts/test.zsh, running test files"
  test_case "leaves SIGINT to act as it does outside the runner"

  # Given - a test file whose child sends itself INT
  print -r -- "/bin/zsh -f -c 'kill -INT \$\$; print -r -- survived'" \
    > "${PROBE_ROOT}/signal.test.zsh"

  # When - running it
  run_runner "${PROBE_ROOT}/signal.test.zsh"

  # Then - the child stopped, rather than ignoring INT
  expect_missing "output" "survived" "${RUNNER_OUTPUT}"

  return 0
}

# Tests that a stopped run stops its test files and cleans up.
#
# - INT isn't sent, as a background job in a script ignores it, and the runner
#   handles all three signals alike.
test_stop() {
  describe "scripts/test.zsh, when stopped"
  test_stop_signal HUP 129
  test_stop_signal TERM 143

  return 0
}

# Tests one signal that stops the runner, and the status it exits with.
#
# - It waits for the slow file to start, which is after the runner's traps are
#   set, so a slow machine can't send the signal too early.
test_stop_signal() {
  if ((${#} != 2)); then
    print -r -- "test_stop_signal needs a signal and a status" >&2

    return 2
  fi

  local case_dir="${PROBE_ROOT}/stop-${1}"
  local -a leftovers
  local -i runner_pid runner_status

  test_case "exits ${2} on ${1}, and stops its test files"

  # Given - a running test file that would write a marker after 3 seconds
  mkdir -p -- "${case_dir}/temp"
  print -r -- "print started > '${case_dir}/started';" \
    "sleep 3; print -r -- finished > '${case_dir}/marker'" \
    > "${case_dir}/slow.test.zsh"
  TMPDIR="${case_dir}/temp" /bin/zsh -f "${TEST_RUNNER}" \
    "${case_dir}/slow.test.zsh" > /dev/null 2>&1 &
  runner_pid="$!"
  wait_for_file "${case_dir}/started"

  # When - sending the runner the signal, then waiting past the marker's time
  kill -s "${1}" "${runner_pid}"
  wait "${runner_pid}"
  runner_status="$?"
  sleep 4
  leftovers=("${case_dir}/marker"(N) "${case_dir}/temp"/*(DN))

  # Then - its test file wrote no marker, and it left no temporary files
  expect_equal "status" "${2}" "${runner_status}"
  expect_equal "leftovers" "" "${leftovers[*]}"

  return 0
}

# Tests that a test file printing a zsh scope warning fails, though it exits 0.
test_warnings() {
  describe "scripts/test.zsh, finding scope warnings"
  test_case "fails a test file that prints a warning"

  # Given - a test file that creates a global
  print -r -- "setopt warn_create_global; f() { leaked=1; }; f" \
    > "${PROBE_ROOT}/warn.test.zsh"

  # When - running it
  run_runner "${PROBE_ROOT}/warn.test.zsh"

  # Then - the run fails, and shows both the warning and why
  expect_equal "status" "1" "${RUNNER_STATUS}"
  expect_contains "warning" "created globally" "${RUNNER_OUTPUT}"
  expect_contains "reason" "warn.test.zsh printed a zsh warning" \
    "${RUNNER_OUTPUT}"

  test_case "fails a test file that prints a warning's words on stdout"

  # Given - a test file with those words in its normal output
  print -r -- "print -r -- 'set in enclosing scope'" \
    > "${PROBE_ROOT}/words.test.zsh"

  # When - running it
  run_runner "${PROBE_ROOT}/words.test.zsh"

  # Then - the run fails, as one log can't tell stdout from stderr
  expect_equal "status" "1" "${RUNNER_STATUS}"
  expect_contains "reason" "words.test.zsh printed a zsh warning" \
    "${RUNNER_OUTPUT}"

  return 0
}

# Waits up to 10 seconds for a file to appear.
wait_for_file() {
  if ((${#} != 1)); then
    print -r -- "wait_for_file needs a path" >&2

    return 2
  fi

  local -i waited=0

  while [[ ! -e ${1} && ${waited} -lt 100 ]]; do
    sleep 0.1
    waited=$((waited + 1))
  done

  return 0
}

# Makes the scratch folder, runs every test, then removes it.
main() {
  local probe_root

  if ! probe_root="$(mktemp -d "${${TMPDIR:-/tmp}%/}/runner-test.XXXXXX")"; then
    print -r -- "the runner tests need a scratch folder" >&2

    return 1
  fi

  typeset -g PROBE_ROOT="${probe_root}"
  test_lost_log
  test_output_order
  test_results
  test_signals
  test_stop
  test_warnings
  finish_checks "runner"

  return "$?"
}

# Removes the scratch folder however the run ends. zsh skips EXIT on a signal
# unless the signal's own trap exits.
trap 'if [[ -n ${PROBE_ROOT} ]]; then rm -rf -- "${PROBE_ROOT:?}"; fi' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

main "$@"
exit "$?"
