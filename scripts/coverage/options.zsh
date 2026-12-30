# Reads the flags `scripts/test.zsh` and `scripts/coverage.zsh` both take.
#
# - Sourced by both, so they accept and refuse the same things.

# Test files to run, as named. Empty means every test file.
typeset -ga TEST_FILES=()

# Text a test file's name must contain, or empty for any name.
typeset -g TEST_FILTER=""

# Seconds each test file may take.
typeset -gi TEST_TIME_LIMIT=0

# Longest time limit taken, in digits, which is over 11 days.
#
# - A longer number could overflow, and zsh would only warn.
typeset -gri TIME_LIMIT_MAX_DIGITS=6

# Sets TEST_FILES to the files to run, from the default ones it's given.
#
# - Named files replace the default ones, and the filter then applies to either.
#
# - It fails when no file is left, as a run that finds nothing must not pass.
choose_test_files() {
  local test_file
  local -a all_files=("$@") matching_files=()

  if ((${#TEST_FILES} > 0)); then
    all_files=("${TEST_FILES[@]}")
  fi

  if ((${#all_files} == 0)); then
    print -r -- "found no test files to run" >&2

    return 1
  fi

  for test_file in "${all_files[@]}"; do
    if [[ ${test_file:t} == *"${TEST_FILTER}"* ]]; then
      matching_files+=("${test_file}")
    fi
  done

  if ((${#matching_files} == 0)); then
    print -r -- "no test file's name contains: ${TEST_FILTER}" >&2

    return 1
  fi

  typeset -ga TEST_FILES=("${matching_files[@]}")

  return 0
}

# Reports whether a value is a whole number of seconds above zero.
is_time_limit() {
  if ((${#} != 1)); then
    print -r -- "is_time_limit needs a value" >&2

    return 2
  fi

  if [[ ${1} == <-> && ${#1} -le ${TIME_LIMIT_MAX_DIGITS} ]]; then
    if ((${1} > 0)); then
      return 0
    fi
  fi

  return 1
}

# Prints what's wrong with the arguments, then how to call the script.
print_usage() {
  if ((${#} != 1)); then
    print -r -- "print_usage needs a problem" >&2

    return 2
  fi

  print -rl -- "${1}" "usage: ${ZSH_ARGZERO:t} [--filter <text>]\
 [--time-limit <seconds>] [<test file> ...]" >&2

  return 0
}

# Reads one flag and its value, returning 2 for either it can't take.
#
# - An empty filter is refused, as it would run every file.
read_test_flag() {
  if ((${#} != 2)); then
    print -r -- "read_test_flag needs a flag and a value" >&2

    return 2
  fi

  case "${1}" in
    --filter)
      if [[ -z ${2} || ${2} == --* ]]; then
        print_usage "--filter needs part of a test file's name"

        return 2
      fi

      typeset -g TEST_FILTER="${2}"
      ;;
    --time-limit)
      if ! is_time_limit "${2}"; then
        print_usage "--time-limit needs a whole number of seconds above 0"

        return 2
      fi

      typeset -gi TEST_TIME_LIMIT="${2}"
      ;;
    *)
      print_usage "unknown flag: ${1}"

      return 2
      ;;
  esac

  return 0
}

# Reads the flags, then the test files, returning 2 for any it can't take.
#
# - It takes the default time limit, then the script's own arguments.
#
# - A flag after a file name is refused, rather than run as a file.
read_test_options() {
  if ((${#} == 0)); then
    print -r -- "read_test_options needs a default time limit" >&2

    return 2
  fi

  local test_file

  typeset -gi TEST_TIME_LIMIT="${1}"
  shift

  while [[ ${1:-} == -* ]]; do
    if ! read_test_flag "${1}" "${2:-}"; then
      return 2
    fi

    shift 2
  done

  for test_file in "$@"; do
    if [[ ${test_file} == -* ]]; then
      print_usage "flags go before file names: ${test_file}"

      return 2
    fi
  done

  typeset -ga TEST_FILES=("$@")

  return 0
}
