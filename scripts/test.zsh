#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH

# Keeps the caller's PATH, which the formatter test needs to find Node.
#
# - A caller that already pinned its own PATH, such as the coverage tool,
#   passes the original on.
typeset -gx CALLER_PATH="${CALLER_PATH:-${PATH}}"
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Runs the named test files, or every `test/*.test.zsh`, side by side.
#
# - Test files share only read-only fixtures, and each makes its own scratch
#   folders, so they can run at once. Each one's output is printed in order
#   once it ends.
#
# - `--filter <text>` runs only the files whose name contains the text, and
#   `--time-limit <seconds>` sets how long each may take. Flags go first.

# How many seconds each test file may take, unless `--time-limit` says.
#
# - The slowest take about 10 seconds alone (2026-12-30). The rest is room for
#   a slow CI runner, or a busy Mac running every file at once.
typeset -gri DEFAULT_TIME_LIMIT=300

# Inside a function, $0 is the function's name, so capture paths here.
typeset -gr OPTIONS_LIB="${0:A:h}/coverage/options.zsh"

# How long a timed-out file has to clean up between TERM and KILL, in the
# hundredths of a second zselect takes.
typeset -gri STOP_GRACE=200

# The folder holding every test file.
typeset -gr TEST_DIR="${0:A:h:h}/test"

# The folder holding each test file's output until it's printed.
typeset -g TEST_LOG_DIR=""

# The background job supervising each test file, in the order they started.
typeset -ga TEST_PIDS=()

# Prints each test file's output in order, and counts the ones that failed.
collect_test_files() {
  local test_file
  local -i failed_files=0 index=0 test_status

  for test_file in "$@"; do
    index=$((index + 1))
    wait "${TEST_PIDS[index]}"
    test_status="$?"

    if ! print_test_log "${test_file:t}" "${TEST_LOG_DIR}/${index}.log"; then
      test_status=1
    fi

    if [[ -e ${TEST_LOG_DIR}/${index}.timeout ]]; then
      print -r -- "${test_file:t} timed out (${TEST_TIME_LIMIT} seconds)" >&2
      test_status=1
    fi

    if ((test_status != 0)); then
      print -r -- "${test_file:t} failed" >&2
      failed_files=$((failed_files + 1))
    fi
  done

  if ((failed_files > 0)); then
    print -r -- "${failed_files} test files failed" >&2

    return 1
  fi

  return 0
}

# Prints a process's ID, then its descendants', one per line.
list_process_tree() {
  if ((${#} != 1)); then
    print -r -- "list_process_tree needs a process ID" >&2

    return 2
  fi

  local child_pid child_text

  print -r -- "${1}"
  child_text="$(pgrep -P "${1}")"

  for child_pid in ${(f)child_text}; do
    list_process_tree "${child_pid}"
  done

  return 0
}

# Prints an ended test file's log, and fails if it holds a scope warning.
#
# - It takes the test file's name and its log. A log that can't be read or
#   printed fails too, as nobody would see what it said.
#
# - warn_create_global and warn_nested_var only warn, so a test could pass
#   while printing them, as one did.
#
# - The log holds only what the test file prints. The hook tests record
#   warnings from the hooks they run themselves, through
#   test/hook_helpers.zsh.
#
# - The log can't tell stdout from stderr, so a test that prints a warning's
#   words on stdout fails too.
print_test_log() {
  if ((${#} != 2)); then
    print -r -- "print_test_log needs a test file's name and its log" >&2

    return 2
  fi

  local log_text

  if ! log_text="$(< "${2}")"; then
    print -r -- "could not read the output of ${1}" >&2

    return 1
  fi

  # Not `print`, which returns 0 when stdout is closed and nothing is written.
  if ! cat -- "${2}"; then
    print -r -- "could not print the output of ${1}" >&2

    return 1
  fi

  if [[ ${log_text} == *(created globally|set in enclosing scope)* ]]; then
    print -r -- "${1} printed a zsh warning" >&2

    return 1
  fi

  return 0
}

# Runs one test file, given with a marker to make if it reaches the time limit.
#
# - It runs as its own job, so it stops the watchdog as soon as the file ends,
#   not once the runner collects it. By then another process could have the
#   file's ID, and the watchdog would stop that.
#
# - A background job in a script starts with INT and QUIT ignored, which every
#   process it runs would inherit, so a test's signals would act differently
#   here than when run alone. The file's job restores them first.
run_test_file() {
  local -i test_pid test_status watchdog_pid

  # Without this, each nested job would run at a lower priority again.
  setopt local_options no_bg_nice

  {
    trap - INT QUIT
    /bin/zsh -f "${1}"
  } &

  test_pid="$!"

  # The watchdog must not hold the log, or the runner's output, open.
  stop_after_limit "${test_pid}" "${2}" > /dev/null 2>&1 &
  watchdog_pid="$!"

  wait "${test_pid}"
  test_status="$?"

  # After a timeout, the watchdog still has to stop what the file left.
  if [[ ! -e ${2} ]]; then
    kill -TERM "${watchdog_pid}" 2> /dev/null
  fi

  wait "${watchdog_pid}"

  return "${test_status}"
}

# Sends a signal to each process given, and to all their descendants.
#
# - Every tree is listed before anything is stopped, as a stopped parent's
#   children are moved to another parent and can't be found from it.
signal_process_trees() {
  if ((${#} == 0)); then
    print -r -- "signal_process_trees needs a signal" >&2

    return 2
  fi

  local process_id
  local -aU tree_pids=()

  for process_id in "${@[2,-1]}"; do
    tree_pids+=("${(@f)$(list_process_tree "${process_id}")}")
  done

  tree_pids=("${(@)tree_pids:#}")

  if ((${#tree_pids} > 0)); then
    kill -s "${1}" -- "${tree_pids[@]}" 2> /dev/null
  fi

  return 0
}

# Starts each test file in the background, keeping its output in a log.
#
# - Never copy stderr to a second file with another redirect. zsh's multios
#   does that in a process the shell doesn't wait for, so the runner once
#   missed warnings by reading that file too early, and printed lines out of
#   order.
start_test_files() {
  local log_dir test_file
  local -i index=0

  if ! log_dir="$(mktemp -d "${${TMPDIR:-/tmp}%/}/test-logs.XXXXXX")"; then
    print -r -- "could not make a folder for the test output" >&2

    return 1
  fi

  typeset -g TEST_LOG_DIR="${log_dir}"

  for test_file in "$@"; do
    index=$((index + 1))
    run_test_file "${test_file}" "${log_dir}/${index}.timeout" \
      > "${log_dir}/${index}.log" 2>&1 &
    typeset -ga TEST_PIDS=("${TEST_PIDS[@]}" "$!")
  done

  return 0
}

# Stops a test file at the time limit, given its process ID and the marker.
#
# - zselect is a builtin, so stopping this job leaves no `sleep` behind.
#
# - KILL lists the trees again, to catch what a trap started, from every ID in
#   the first list, as a child can outlive the parent that led to it.
stop_after_limit() {
  local -a tree_pids
  local -i waited_seconds=0

  while ((waited_seconds < TEST_TIME_LIMIT)); do
    zselect -t 100
    waited_seconds=$((waited_seconds + 1))
  done

  : > "${2}"
  tree_pids=("${(@f)$(list_process_tree "${1}")}")
  kill -TERM -- "${tree_pids[@]}"
  zselect -t "${STOP_GRACE}"
  signal_process_trees KILL "${tree_pids[@]}"

  return 0
}

# Runs the test files, and fails if any of them does.
main() {
  if ! read_test_options "${DEFAULT_TIME_LIMIT}" "$@"; then
    return 2
  fi

  if ! choose_test_files "${TEST_DIR}"/*.test.zsh(N); then
    return 1
  fi

  if ! start_test_files "${TEST_FILES[@]}"; then
    return 1
  fi

  collect_test_files "${TEST_FILES[@]}"

  return "$?"
}

if ! zmodload zsh/zselect; then
  print -r -- "could not load zsh/zselect" >&2
  exit 1
fi

if ! source "${OPTIONS_LIB}"; then
  print -r -- "could not load ${OPTIONS_LIB}" >&2
  exit 1
fi

# Removes the output folder however the run ends. A signal also stops the test
# files, as background jobs in a script ignore SIGINT and would run on.
trap 'if [[ -n ${TEST_LOG_DIR} ]]; then rm -rf -- "${TEST_LOG_DIR:?}"; fi' EXIT
trap 'signal_process_trees TERM "${TEST_PIDS[@]}"; exit 129' HUP
trap 'signal_process_trees TERM "${TEST_PIDS[@]}"; exit 130' INT
trap 'signal_process_trees TERM "${TEST_PIDS[@]}"; exit 143' TERM

main "$@"
exit "$?"
