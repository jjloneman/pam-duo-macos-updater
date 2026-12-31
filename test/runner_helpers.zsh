# A scratch folder for small test files, and the test runner run on them.
#
# - Sourced by the runner's test files, which set TEST_RUNNER and source
#   `test/helpers.zsh` too.

typeset -g PROBE_ROOT=""
typeset -g RUNNER_OUTPUT=""
typeset -gi RUNNER_STATUS=0

# Checks that every process whose ID a file lists has ended.
expect_ended() {
  if ((${#} != 2)); then
    print -r -- "expect_ended needs a name and a file of process IDs" >&2

    return 2
  fi

  local process_id
  local -a running_ids=()

  if [[ ! -s ${2} ]]; then
    fail_check "${1}" "no process ID was written to ${2}"

    return 0
  fi

  for process_id in ${(f)"$(< "${2}")"}; do
    if kill -0 "${process_id}" 2> /dev/null; then
      running_ids+=("${process_id}")
    fi
  done

  expect_equal "${1}" "" "${running_ids[*]}"

  return 0
}

# Prints the IDs of a process's descendants, one per line.
list_descendants() {
  if ((${#} != 1)); then
    print -r -- "list_descendants needs a process ID" >&2

    return 2
  fi

  local child_pid child_text

  child_text="$(pgrep -P "${1}")"

  for child_pid in ${(f)child_text}; do
    print -r -- "${child_pid}"
    list_descendants "${child_pid}"
  done

  return 0
}

# Makes the scratch folder, or stops the whole file, as no test runs without it.
make_probe_root() {
  local probe_root

  if ! probe_root="$(mktemp -d "${${TMPDIR:-/tmp}%/}/runner-test.XXXXXX")"; then
    print -r -- "the runner tests need a scratch folder" >&2

    exit 1
  fi

  typeset -g PROBE_ROOT="${probe_root}"

  return 0
}

# Removes the scratch folder, if there is one.
remove_probe_root() {
  if [[ -n ${PROBE_ROOT} ]]; then
    rm -rf -- "${PROBE_ROOT:?}"
  fi

  typeset -g PROBE_ROOT=""

  return 0
}

# Runs the runner with the given arguments, keeping its output and status.
run_runner() {
  local runner_output
  local -i runner_status

  runner_output="$(/bin/zsh -f "${TEST_RUNNER}" "$@" 2>&1)"
  runner_status="$?"
  typeset -g RUNNER_OUTPUT="${runner_output}"
  typeset -gi RUNNER_STATUS="${runner_status}"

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
