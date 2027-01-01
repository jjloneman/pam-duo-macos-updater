#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH

# Keeps the caller's PATH, which the formatter test needs to find Node.
typeset -gx CALLER_PATH="${PATH}"
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Breaks each safety-critical line in turn, and checks that a test notices.
#
# - Run from the repo root. `test/mutations.txt` lists the lines, each with a
#   change that breaks it and the test files that should fail.
#
# - It changes a scratch copy, never the working tree, and puts each file back
#   before the next mutation, so a failure has one cause.
#
# - A mutation is killed only when a check fails. Tests that stop for another
#   reason, such as a file that no longer parses, prove nothing, so that's an
#   error.
#
# - `--check` only checks that every mutation still applies, and runs no tests.
#   A name, or part of one, picks the mutations it's in.
#
# - It exits 0 when every mutation is killed, 1 when one survives or can't be
#   tried, and 2 when called wrongly.

# Where the list is, from the repo root.
typeset -gr LIST_FILE="test/mutations.txt"

# Inside a function, $0 is the function's name, so capture this here.
typeset -gr SCRIPTS_DIR="${0:A:h}"

# Order: this reads SCRIPTS_DIR, so it has to follow it.
typeset -gr TEST_RUNNER="${SCRIPTS_DIR}/test.zsh"

# The numbers of the mutations to try, which choose_mutations sets.
typeset -ga CHOSEN_MUTATIONS=()

typeset -gi IS_CHECK_ONLY=0
typeset -g NAME_FILTER=""

# The scratch folder, holding the copy of the tree and the file put back.
typeset -g SCRATCH_DIR=""

# Checks that a mutation applies, parses, and names tests that exist.
check_mutation() {
  if ((${#} != 1)); then
    print -r -- "check_mutation needs a mutation's number" >&2

    return 2
  fi

  local file="${MUTATION_FILES[${1}]}"

  # The copy keeps links, so a change would be written to where one leads.
  if [[ ${file:A} != "${PWD:A}/${file}" ]]; then
    print -r -- "${file} is reached through a link" >&2

    return 1
  fi

  if ! change_lines "${PWD}" "${1}"; then
    return 1
  fi

  if ! /bin/zsh -f -n -c "${(F)CHANGED_LINES}"; then
    print -r -- "the changed file doesn't parse" >&2

    return 1
  fi

  find_test_files "${PWD}" "${MUTATION_TESTS[${1}]}"

  return "$?"
}

# Checks every chosen mutation before any is tried, naming each that fails.
check_mutations() {
  local number
  local -i failed_count=0

  for number in "${CHOSEN_MUTATIONS[@]}"; do
    if ! check_mutation "${number}"; then
      print -r -- "error: ${MUTATION_NAMES[${number}]}: can't be tried, so" \
        "fix ${LIST_FILE}, then run pnpm mutate" >&2
      failed_count=$((failed_count + 1))
    fi
  done

  if ((failed_count > 0)); then
    return 1
  fi

  return 0
}

# Picks the mutations whose name contains the text given, failing on none.
choose_mutations() {
  local -a chosen=()
  local -i number

  for ((number = 1; number <= ${#MUTATION_NAMES}; number++)); do
    if [[ ${MUTATION_NAMES[number]} == *"${NAME_FILTER}"* ]]; then
      chosen+=("${number}")
    fi
  done

  if ((${#chosen} == 0)); then
    print -r -- "no mutation's name contains: ${NAME_FILTER}" >&2

    return 1
  fi

  typeset -ga CHOSEN_MUTATIONS=("${chosen[@]}")

  return 0
}

# Makes the scratch folder and the copy of the tree in it.
make_scratch_copy() {
  local scratch_dir

  if ! scratch_dir="$(mktemp -d "${${TMPDIR:-/tmp}%/}/mutate.XXXXXX")"; then
    print -r -- "could not make a scratch folder" >&2

    return 1
  fi

  typeset -g SCRATCH_DIR="${scratch_dir}"

  if ! mkdir -- "${scratch_dir}/tree"; then
    print -r -- "could not make ${scratch_dir}/tree" >&2

    return 1
  fi

  copy_tree "${scratch_dir}/tree"

  return "$?"
}

# Reads `--check` and the text to pick mutations by.
read_arguments() {
  local argument

  for argument in "$@"; do
    if [[ ${argument} == --check && ${IS_CHECK_ONLY} == 0 ]]; then
      typeset -gi IS_CHECK_ONLY=1
    elif [[ -z ${argument} || ${argument} == -* || -n ${NAME_FILTER} ]]; then
      print -r -- "usage: mutate.zsh [--check] [<part of a name>]" >&2

      return 2
    else
      typeset -g NAME_FILTER="${argument}"
    fi
  done

  return 0
}

# Checks the mutations, then tries them unless only the check was asked for.
main() {
  if ! read_arguments "$@"; then
    return 2
  fi

  if ! read_mutations "${LIST_FILE}"; then
    return 1
  fi

  if ! choose_mutations; then
    return 1
  fi

  if ! check_mutations; then
    return 1
  fi

  if ((IS_CHECK_ONLY)); then
    print -r -- "${#CHOSEN_MUTATIONS} mutations apply"

    return 0
  fi

  if ! make_scratch_copy; then
    return 1
  fi

  if ! run_unchanged_tests; then
    return 1
  fi

  try_mutations

  return "$?"
}

# A sourced file can stop partway and still return, so check each loaded.
for MUTATE_LIB in "${SCRIPTS_DIR}/coverage/tree.zsh" \
  "${SCRIPTS_DIR}"/mutate/{changes,list,trials}.zsh; do
  if ! source "${MUTATE_LIB}"; then
    print -r -- "could not load ${MUTATE_LIB}" >&2
    exit 1
  fi
done

# Removes the scratch copy however the run ends. zsh skips EXIT on a signal
# unless the signal's own trap exits.
#
# - A signal sent to this process alone waits for the tests it's running, which
#   their time limit ends. Ctrl-C also reaches the tests, so it stops at once.
trap 'if [[ -n ${SCRATCH_DIR} ]]; then rm -rf -- "${SCRATCH_DIR:?}"; fi' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

main "$@"
exit "$?"
