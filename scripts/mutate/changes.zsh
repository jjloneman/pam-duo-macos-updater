# Works out a mutated file's text, without writing it anywhere.
#
# - Sourced by `scripts/mutate.zsh`, after `list.zsh`, which reads the
#   mutations.

# One mutated file's lines, which change_lines sets.
typeset -ga CHANGED_LINES=()

# The first and last line of a function or constant, which find_block sets.
typeset -gi BLOCK_END=0 BLOCK_START=0

# The one line in that block holding the text to change, which find_text sets.
typeset -gi TEXT_LINE=0

# Sets CHANGED_LINES to a mutation's file with its one change made.
#
# - It takes the tree's root and the mutation's number.
change_lines() {
  if ((${#} != 2)); then
    print -r -- "change_lines needs a root and a mutation's number" >&2

    return 2
  fi

  local block="${MUTATION_BLOCKS[${2}]}" file="${MUTATION_FILES[${2}]}"
  local file_text line old_text="${MUTATION_OLD_TEXTS[${2}]}"
  local -a file_lines

  if ! file_text="$(< "${1}/${file}")"; then
    return 1
  fi

  file_lines=("${(@f)file_text}")

  if ! find_block "${block}" "${file_lines[@]}"; then
    print -r -- "${file} has no function or constant named ${block}" >&2

    return 1
  fi

  if ! find_text "${old_text}" "${file_lines[@]}"; then
    return 1
  fi

  line="${file_lines[TEXT_LINE]}"
  file_lines[TEXT_LINE]="${line%%"${old_text}"*}${MUTATION_NEW_TEXTS[${2}]}"
  file_lines[TEXT_LINE]+="${line#*"${old_text}"}"
  typeset -ga CHANGED_LINES=("${file_lines[@]}")

  return 0
}

# Sets BLOCK_START and BLOCK_END to the lines of a function or constant.
#
# - It takes the name, then the file's lines.
#
# - A block ends before the next line that starts with a letter or `#`, as
#   lint puts a comment above every function.
find_block() {
  if ((${#} == 0)); then
    print -r -- "find_block needs a name and a file's lines" >&2

    return 2
  fi

  local line name="${1}"
  local -i end_line=0 line_number=0 start_line=0

  shift

  for line in "$@"; do
    line_number=$((line_number + 1))

    if ((start_line > 0)); then
      if [[ ${line} == [A-Za-z\#]* ]]; then
        break
      fi
    elif [[ ${line} == "${name}() {" ||
      ${line} == "typeset -"*" ${name}="* ]]; then
      start_line="${line_number}"
    fi

    end_line="${line_number}"
  done

  if ((start_line == 0)); then
    return 1
  fi

  typeset -gi BLOCK_END="${end_line}" BLOCK_START="${start_line}"

  return 0
}

# Sets TEXT_LINE to the line of the block find_block found that holds a text.
#
# - It takes the text, then the file's lines.
#
# - The text must be there exactly once, or nobody could say what was changed.
find_text() {
  if ((${#} == 0)); then
    print -r -- "find_text needs a text and a file's lines" >&2

    return 2
  fi

  local rest text="${1}"
  local -i found_count=0 found_line=0 line_number

  shift

  for ((line_number = BLOCK_START; line_number <= BLOCK_END; line_number++)); do
    rest="${@[line_number]}"

    while [[ ${rest} == *"${text}"* ]]; do
      found_count=$((found_count + 1))
      found_line="${line_number}"
      rest="${rest#*"${text}"}"
    done
  done

  if ((found_count != 1)); then
    print -r -- "its text is there ${found_count} times, not once: ${text}" >&2

    return 1
  fi

  typeset -gi TEXT_LINE="${found_line}"

  return 0
}
