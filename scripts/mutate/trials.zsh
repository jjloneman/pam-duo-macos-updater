# Runs the tests on a scratch copy, unchanged and then with each mutation.
#
# - Sourced by `scripts/mutate.zsh`, which makes the copy, in
#   `${SCRATCH_DIR}/tree`, and sets CHOSEN_MUTATIONS and TEST_RUNNER.

# How many seconds each test file may take.
#
# - The slowest listed takes about 3 seconds alone (2027-01-01). The rest is
#   room for a busy Mac.
typeset -gri TEST_TIME_LIMIT_SECONDS=120

# The checks that failed in the last test run, and how it ended.
typeset -ga FAILED_CHECKS=()
typeset -g TEST_OUTPUT=""
typeset -gi TEST_STATUS=0

# The test files whose name contains a text, which find_test_files sets.
typeset -ga FOUND_TEST_FILES=()

# Finds the test files in a tree whose name contains a text, failing on none.
#
# - It leaves out this tool's own tests, as one of them reads the list and so
#   fails on any changed tree, which would make every mutation look caught.
find_test_files() {
  if ((${#} != 2)); then
    print -r -- "find_test_files needs a root and part of a name" >&2

    return 2
  fi

  local test_file
  local -a test_files=()

  for test_file in "${1}"/test/*"${2}"*.test.zsh(N); do
    if [[ ${test_file:t} != mutate* ]]; then
      test_files+=("${test_file}")
    fi
  done

  if ((${#test_files} == 0)); then
    print -r -- "no test file's name contains: ${2}" >&2

    return 1
  fi

  typeset -ga FOUND_TEST_FILES=("${test_files[@]}")

  return 0
}

# Prints how a mutation fared, given its name, and succeeds only for a kill.
report_result() {
  if ((${#} != 1)); then
    print -r -- "report_result needs a mutation's name" >&2

    return 2
  fi

  if ((TEST_STATUS == 0)); then
    print -r -- "SURVIVED: ${1}: no test noticed, so add one that does" >&2

    return 1
  fi

  if ((${#FAILED_CHECKS} == 0)); then
    print -r -- "${TEST_OUTPUT}" >&2
    print -r -- "error: ${1}: the tests stopped, but no check failed" >&2

    return 1
  fi

  print -r -- "killed: ${1}: ${#FAILED_CHECKS} failed, first:" \
    "${FAILED_CHECKS[1]#not ok: }"

  return 0
}

# Runs the copy's tests, keeping how they ended and the checks that failed.
#
# - It takes part of the test files' names.
run_tests() {
  if ((${#} != 1)); then
    print -r -- "run_tests needs part of a test file's name" >&2

    return 2
  fi

  local test_output
  local -a output_lines
  local -i test_status

  if ! find_test_files "${SCRATCH_DIR}/tree" "${1}"; then
    return 1
  fi

  # From inside the copy, or a relative path would reach the working tree.
  test_output="$(
    if cd "${SCRATCH_DIR:?}/tree" 2>&1; then
      /bin/zsh -f "${TEST_RUNNER}" --time-limit "${TEST_TIME_LIMIT_SECONDS}" \
        "${FOUND_TEST_FILES[@]}" 2>&1
    else
      exit 1
    fi
  )"
  test_status="$?"
  output_lines=("${(@f)test_output}")
  typeset -ga FAILED_CHECKS=("${(@M)output_lines:#not ok: *}")
  typeset -g TEST_OUTPUT="${test_output}"
  typeset -gi TEST_STATUS="${test_status}"

  return 0
}

# Runs each chosen mutation's tests on the unchanged copy, which must pass.
#
# - Otherwise every mutation would look killed.
run_unchanged_tests() {
  local number test_filter
  local -aU test_filters=()

  for number in "${CHOSEN_MUTATIONS[@]}"; do
    test_filters+=("${MUTATION_TESTS[${number}]}")
  done

  for test_filter in "${test_filters[@]}"; do
    if ! run_tests "${test_filter}"; then
      return 1
    fi

    if ((TEST_STATUS != 0)); then
      print -r -- "${TEST_OUTPUT}" >&2
      print -r -- "error: the ${test_filter} tests fail with nothing" \
        "changed, so they can't show that a mutation is caught" >&2

      return 1
    fi
  done

  return 0
}

# Makes one change in the copy, runs its tests, and puts the file back.
#
# - It returns 1 if the mutation wasn't killed, and 2 if the copy can't be
#   trusted any more, which ends the run.
try_mutation() {
  if ((${#} != 1)); then
    print -r -- "try_mutation needs a mutation's number" >&2

    return 2
  fi

  local copied_file="${SCRATCH_DIR}/tree/${MUTATION_FILES[${1}]}"
  local original_file="${SCRATCH_DIR}/original"

  if ! cp -p -- "${copied_file}" "${original_file}"; then
    return 2
  fi

  if ! change_lines "${SCRATCH_DIR}/tree" "${1}"; then
    return 2
  fi

  if ! print -rl -- "${CHANGED_LINES[@]}" > "${copied_file}"; then
    return 2
  fi

  if ! run_tests "${MUTATION_TESTS[${1}]}"; then
    return 2
  fi

  if ! cp -p -- "${original_file}" "${copied_file}"; then
    return 2
  fi

  if ! cmp -s -- "${original_file}" "${copied_file}"; then
    return 2
  fi

  report_result "${MUTATION_NAMES[${1}]}"

  return "$?"
}

# Tries each chosen mutation in turn, and fails unless all are killed.
try_mutations() {
  local number
  local -i killed_count=0 try_status

  for number in "${CHOSEN_MUTATIONS[@]}"; do
    try_mutation "${number}"
    try_status="$?"

    if ((try_status == 0)); then
      killed_count=$((killed_count + 1))
    elif ((try_status == 2)); then
      print -r -- "error: ${MUTATION_NAMES[${number}]}: could not change the" \
        "copy, run its tests, or put it back" >&2

      return 1
    fi
  done

  print -r -- "${killed_count} of ${#CHOSEN_MUTATIONS} mutations killed"

  if ((killed_count != ${#CHOSEN_MUTATIONS})); then
    return 1
  fi

  return 0
}
