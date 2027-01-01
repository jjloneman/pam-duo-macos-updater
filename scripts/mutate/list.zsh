# Reads and checks the list of mutations.
#
# - Sourced by `scripts/mutate.zsh`. The top of `test/mutations.txt` says how
#   an entry is written.

# The fields every mutation has.
typeset -gra MUTATION_FIELD_NAMES=(file find in name tests with)

# Each mutation's fields, in the list's order: the function or constant it's
# in, its file, its name, the text to change and what to, and which tests
# should fail.
typeset -ga MUTATION_BLOCKS=() MUTATION_FILES=() MUTATION_NAMES=()
typeset -ga MUTATION_NEW_TEXTS=() MUTATION_OLD_TEXTS=() MUTATION_TESTS=()

# The fields of the mutation being read.
typeset -gA CURRENT_FIELDS=()

# Checks the mutation just read, and adds it to the others.
#
# - Only the tool's own code may be changed, and never a file outside the
#   scratch copy.
add_current_mutation() {
  local field
  local file="${CURRENT_FIELDS[file]:-}" name="${CURRENT_FIELDS[name]:-}"
  local -i number=$((${#MUTATION_NAMES} + 1))

  for field in "${MUTATION_FIELD_NAMES[@]}"; do
    if [[ -z ${CURRENT_FIELDS[${field}]:-} ]]; then
      print -r -- "mutation ${name:-with no name} has no ${field}:" >&2

      return 1
    fi
  done

  if ((${MUTATION_NAMES[(Ie)${name}]} > 0)); then
    print -r -- "two mutations are named ${name}" >&2

    return 1
  fi

  if [[ ${file} != (bin|lib|libexec)/* || ${file} == *..* ]]; then
    print -r -- "${name} isn't in bin/, lib/ or libexec/: ${file}" >&2

    return 1
  fi

  if [[ ${CURRENT_FIELDS[find]} == "${CURRENT_FIELDS[with]}" ]]; then
    print -r -- "mutation ${name} changes nothing" >&2

    return 1
  fi

  MUTATION_BLOCKS[number]="${CURRENT_FIELDS[in]}"
  MUTATION_FILES[number]="${file}"
  MUTATION_NAMES[number]="${name}"
  MUTATION_NEW_TEXTS[number]="${CURRENT_FIELDS[with]}"
  MUTATION_OLD_TEXTS[number]="${CURRENT_FIELDS[find]}"
  MUTATION_TESTS[number]="${CURRENT_FIELDS[tests]}"

  return 0
}

# Adds one `field: value` line to the mutation being read.
#
# - The value is everything after the first `: `, so it may hold more of them.
read_field() {
  if ((${#} != 1)); then
    print -r -- "read_field needs a line" >&2

    return 2
  fi

  local field="${1%%: *}"

  if [[ ${1} != *": "* || -z ${MUTATION_FIELD_NAMES[(re)${field}]:-} ]]; then
    print -r -- "not a mutation's field: ${1}" >&2

    return 1
  fi

  if [[ -n ${CURRENT_FIELDS[${field}]:-} ]]; then
    print -r -- "a mutation has two lines starting ${field}:, so leave a" \
      "blank line between mutations: ${1}" >&2

    return 1
  fi

  CURRENT_FIELDS[${field}]="${1#*: }"

  return 0
}

# Reads every mutation from the list, stopping at the first mistake.
read_mutations() {
  if ((${#} != 1)); then
    print -r -- "read_mutations needs a list" >&2

    return 2
  fi

  local line list_text

  if ! list_text="$(< "${1}")"; then
    return 1
  fi

  # The blank line added at the end closes the last mutation.
  for line in "${(@f)list_text}" ""; do
    if [[ -n ${line} && ${line} != \#* ]]; then
      if ! read_field "${line}"; then
        return 1
      fi
    elif [[ -z ${line} && ${#CURRENT_FIELDS} -gt 0 ]]; then
      if ! add_current_mutation; then
        return 1
      fi

      typeset -gA CURRENT_FIELDS=()
    fi
  done

  if ((${#MUTATION_NAMES} == 0)); then
    print -r -- "${1} lists no mutations" >&2

    return 1
  fi

  return 0
}
