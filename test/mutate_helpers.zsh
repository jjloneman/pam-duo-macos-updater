# A scratch copy of the mutation fixture, and the spot-check run against it.
#
# - Sourced by `test/mutate*.test.zsh`, which set FIXTURE_DIR and
#   MUTATE_COMMAND first.

typeset -g MUTATE_OUTPUT=""
typeset -gi MUTATE_STATUS=0
typeset -g PROBE_ROOT=""

# Adds a mutation of the fixture's lib/demo.zsh to the scratch copy's list.
#
# - It takes the name, function or constant, text, replacement and test filter.
add_mutation() {
  if ((${#} != 5)); then
    print -r -- "add_mutation needs five fields" >&2

    return 2
  fi

  print -rl -- "" "name: ${1}" "file: lib/demo.zsh" "in: ${2}" "find: ${3}" \
    "with: ${4}" "tests: ${5}" >> "${PROBE_ROOT}/test/mutations.txt"

  return 0
}

# Replaces the scratch folder with a fresh copy of the fixture.
#
# - Its own temporary folder is beside the copy, so a test can see what a run
#   leaves there.
#
# - A test case can't run without it, so a failure stops the whole file.
copy_fixture() {
  local probe_root

  remove_probe_root

  if ! probe_root="$(mktemp -d "${${TMPDIR:-/tmp}%/}/mutate-test.XXXXXX")"; then
    print -r -- "the mutation tests need a scratch folder" >&2

    exit 1
  fi

  typeset -g PROBE_ROOT="${probe_root}/repo"

  if ! mkdir -- "${probe_root}"/{repo,temp}; then
    exit 1
  fi

  if ! cp -R -- "${FIXTURE_DIR}/" "${PROBE_ROOT}"; then
    print -r -- "the mutation tests need a copy of the fixture" >&2

    exit 1
  fi

  return 0
}

# Checks how the last run ended, and that its output holds the text given.
expect_run() {
  if ((${#} != 2)); then
    print -r -- "expect_run needs a status and text" >&2

    return 2
  fi

  expect_equal "status" "${1}" "${MUTATE_STATUS}"
  expect_contains "output" "${2}" "${MUTATE_OUTPUT}"

  return 0
}

# Checks that the last run left the fixture as it was, and no scratch copy.
#
# - git's own cache, `xcrun_db`, can land there where macOS gives no other
#   temporary folder, such as in a sandbox.
expect_untouched() {
  local -a leftovers

  leftovers=("${PROBE_ROOT:h}"/temp/*(DN))
  leftovers=("${(@)leftovers:#*/xcrun_db*}")
  expect_same_file "working tree" "${FIXTURE_DIR}/lib/demo.zsh" \
    "${PROBE_ROOT}/lib/demo.zsh"
  expect_equal "leftovers" "" "${leftovers[*]}"

  return 0
}

# Removes the scratch folder, if there is one.
remove_probe_root() {
  if [[ -n ${PROBE_ROOT} ]]; then
    rm -rf -- "${${PROBE_ROOT:h}:?}"
  fi

  typeset -g PROBE_ROOT=""

  return 0
}

# Runs the spot-check from a folder, keeping its output and status.
run_mutate() {
  if ((${#} == 0)); then
    print -r -- "run_mutate needs a folder, then any arguments" >&2

    return 2
  fi

  local mutate_output
  local -i mutate_status

  mutate_output="$(
    if cd "${1:?}"; then
      env TMPDIR="${PROBE_ROOT:h}/temp" /bin/zsh -f "${MUTATE_COMMAND}" \
        "${@[2,-1]}" 2>&1
    else
      exit 9
    fi
  )"
  mutate_status="$?"
  typeset -g MUTATE_OUTPUT="${mutate_output}"
  typeset -gi MUTATE_STATUS="${mutate_status}"

  return 0
}

# Waits up to 10 seconds for a file to appear.
#
# - It's `test/runner_helpers.zsh`'s own, as that file's PROBE_ROOT would clash
#   with this one's.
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
