#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the test runner's flags choose the files to run, and stop one that
# takes too long.
#
# - It runs a copy of the runner beside three tiny test files, so a flag that's
#   wrongly ignored runs those, rather than this whole suite again.
#
# - A file that hangs gets 5 seconds, as it must start and write its process ID
#   within them, even on a busy Mac.

typeset -gr REPO_ROOT="${0:A:h:h}"

# The copy of the runner, which copy_runner makes.
typeset -g TEST_RUNNER=""

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/runner_helpers.zsh"

# Copies the runner to the scratch folder, with three test files of its own.
copy_runner() {
  local copy_dir="${PROBE_ROOT}/fruit" file_name

  mkdir -p -- "${copy_dir}/test"

  if ! cp -R -- "${REPO_ROOT}/scripts" "${copy_dir}"; then
    print -r -- "the runner tests need a copy of the runner" >&2

    exit 1
  fi

  for file_name in apple-pie apple-tart plum-pie; do
    print -r -- "print ran-${file_name}" \
      > "${copy_dir}/test/${file_name}.test.zsh"
  done

  typeset -g TEST_RUNNER="${copy_dir}/scripts/test.zsh"

  return 0
}

# Tests flags the runner can't take.
test_bad_flags() {
  local bad_flags

  describe "scripts/test.zsh, given a flag it can't take"
  test_case "refuses it, and says how to call it"

  for bad_flags in "--filter" "--filter --time-limit 5" "--time-limit" \
    "--time-limit 0" "--time-limit 1.5" "--time-limit 1234567" \
    "--time-limit soon" "--unknown" "-f" "apple-pie.test.zsh --filter pie"; do
    # When - running it with the flags, split into words
    run_runner ${(s: :)bad_flags}

    # Then - it exits 2 with the usage, and runs nothing
    expect_equal "${bad_flags}: status" "2" "${RUNNER_STATUS}"
    expect_contains "${bad_flags}: usage" "usage: test.zsh" "${RUNNER_OUTPUT}"
    expect_missing "${bad_flags}: output" "ran-" "${RUNNER_OUTPUT}"
  done

  test_case "refuses an empty filter"

  # When - giving a filter with no text
  run_runner --filter ""

  # Then - it exits 2, rather than run every file
  expect_equal "status" "2" "${RUNNER_STATUS}"

  return 0
}

# Tests which files a filter picks.
test_filter() {
  local test_dir="${PROBE_ROOT}/fruit/test"

  describe "scripts/test.zsh --filter"
  test_case "picks from every test file when none is named"

  # When - filtering by text two of the three names contain
  run_runner --filter apple

  # Then - only those two run
  expect_equal "status" "0" "${RUNNER_STATUS}"
  expect_equal "output" $'ran-apple-pie\nran-apple-tart' "${RUNNER_OUTPUT}"

  test_case "picks from the named files, with the flags in either order"

  # When - filtering two named files, with a time limit after the filter
  run_runner --filter pie --time-limit 60 "${test_dir}/apple-pie.test.zsh" \
    "${test_dir}/apple-tart.test.zsh"

  # Then - only the named match runs
  expect_equal "filter first: status" "0" "${RUNNER_STATUS}"
  expect_equal "filter first: output" "ran-apple-pie" "${RUNNER_OUTPUT}"

  # When - giving the time limit first
  run_runner --time-limit 60 --filter pie "${test_dir}/apple-pie.test.zsh" \
    "${test_dir}/apple-tart.test.zsh"

  # Then - the same file runs
  expect_equal "limit first: status" "0" "${RUNNER_STATUS}"
  expect_equal "limit first: output" "ran-apple-pie" "${RUNNER_OUTPUT}"

  return 0
}

# Tests filters that match no file's name.
test_filter_no_match() {
  local filter_text

  describe "scripts/test.zsh --filter"
  test_case "fails when no file's name holds the exact text"

  for filter_text in fruit "apple*"; do
    # When - filtering by the folder's name, or by a pattern
    run_runner --filter "${filter_text}"

    # Then - the run fails, and says why
    expect_equal "${filter_text}: status" "1" "${RUNNER_STATUS}"
    expect_equal "${filter_text}: message" \
      "no test file's name contains: ${filter_text}" "${RUNNER_OUTPUT}"
  done

  return 0
}

# Tests that a stopped runner leaves none of its jobs behind.
test_stopped_jobs() {
  local case_dir="${PROBE_ROOT}/stopped"
  local -i runner_pid

  describe "scripts/test.zsh, when stopped"
  test_case "leaves no test file or watchdog running"

  # Given - a runner whose test file waits
  mkdir -p -- "${case_dir}"
  print -r -- "print started > '${case_dir}/started'; sleep 60" \
    > "${case_dir}/slow.test.zsh"
  /bin/zsh -f "${TEST_RUNNER}" "${case_dir}/slow.test.zsh" > /dev/null 2>&1 &
  runner_pid="$!"
  wait_for_file "${case_dir}/started"
  list_descendants "${runner_pid}" > "${case_dir}/jobs"

  # When - stopping the runner
  kill -TERM "${runner_pid}"
  wait "${runner_pid}"
  sleep 1

  # Then - everything it started has ended
  expect_ended "jobs" "${case_dir}/jobs"

  return 0
}

# Tests a file that hangs beside one that doesn't.
test_time_limit() {
  local case_dir="${PROBE_ROOT}/limit"

  describe "scripts/test.zsh --time-limit"
  test_case "stops a file that hangs, and leaves the others alone"

  # Given - a file that prints a line then waits on a child, and a quick file
  mkdir -p -- "${case_dir}"
  print -rl -- "print partial-output" "sleep 60 &" \
    "print \$! > '${case_dir}/child'" "wait" > "${case_dir}/hang.test.zsh"
  print -r -- "print quick-output" > "${case_dir}/quick.test.zsh"

  # When - running both with a short limit
  run_runner --time-limit 5 "${case_dir}/hang.test.zsh" \
    "${case_dir}/quick.test.zsh"

  # Then - the run fails for the one that hung, with what it printed
  expect_equal "status" "1" "${RUNNER_STATUS}"
  expect_contains "partial output" "partial-output" "${RUNNER_OUTPUT}"
  expect_contains "reason" "hang.test.zsh timed out (5 seconds)" \
    "${RUNNER_OUTPUT}"
  expect_ended "child" "${case_dir}/child"

  # And - the quick one ran and passed
  expect_contains "other output" "quick-output" "${RUNNER_OUTPUT}"
  expect_missing "other file" "quick.test.zsh" "${RUNNER_OUTPUT}"

  return 0
}

# Tests processes that TERM doesn't stop.
test_time_limit_kill() {
  local case_dir="${PROBE_ROOT}/kill"

  describe "scripts/test.zsh --time-limit"
  test_case "ends a file, or a file's child, that ignores TERM"

  # Given - a file that ignores TERM, and one whose child alone does
  mkdir -p -- "${case_dir}"
  print -rl -- "trap '' TERM" "print \$\$ > '${case_dir}/file'" \
    "while true; do sleep 0.2; done" > "${case_dir}/stubborn.test.zsh"
  print -rl -- "{ trap '' TERM; exec sleep 60 } &" \
    "print \$! > '${case_dir}/child'" "wait" > "${case_dir}/orphan.test.zsh"

  # When - running both with a short limit
  run_runner --time-limit 5 "${case_dir}/stubborn.test.zsh" \
    "${case_dir}/orphan.test.zsh"

  # Then - both time out, and neither process is left
  expect_contains "stubborn file" "stubborn.test.zsh timed out" \
    "${RUNNER_OUTPUT}"
  expect_contains "orphan's file" "orphan.test.zsh timed out" "${RUNNER_OUTPUT}"
  expect_ended "stubborn process" "${case_dir}/file"
  expect_ended "orphan process" "${case_dir}/child"

  return 0
}

# Tests that a file within the limit is left alone, and ends the run.
test_time_limit_unreached() {
  local -i run_seconds started_at

  describe "scripts/test.zsh --time-limit"
  test_case "doesn't wait for the limit once every file has ended"

  # Given - a file that fails with a status of its own
  print -rl -- "print own-output" "exit 3" > "${PROBE_ROOT}/early.test.zsh"

  # When - running it with a long limit
  started_at="${SECONDS}"
  run_runner --time-limit 60 "${PROBE_ROOT}/early.test.zsh"
  run_seconds=$((SECONDS - started_at))

  # Then - it's an ordinary failure, well before the limit
  expect_contains "output" "own-output" "${RUNNER_OUTPUT}"
  expect_contains "failing file" "early.test.zsh failed" "${RUNNER_OUTPUT}"
  expect_missing "timeout" "timed out" "${RUNNER_OUTPUT}"
  expect_equal "ended early" "1" "$((run_seconds < 30))"

  return 0
}

# Makes the scratch folder, then runs every test.
main() {
  make_probe_root
  copy_runner
  test_bad_flags
  test_filter
  test_filter_no_match
  test_stopped_jobs
  test_time_limit
  test_time_limit_kill
  test_time_limit_unreached
  finish_checks "runner options"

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
