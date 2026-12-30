# Copies a file with some of its lines replaced, for tests that run a copy of
# the tool with its real paths swapped for a sandbox's.

# Copies a file, replacing whole lines.
#
# - It takes the file, the copy's path, then pairs of a line and its
#   replacement.
#
# - Each line must be in the file exactly once, or the test file stops there, as
#   a copy with a line left as it was could reach a real path.
#
# - The copy keeps the file's line numbers, which coverage uses. An empty
#   replacement blanks a line rather than removing it.
replace_lines() {
  if ((${#} < 4 || ${#} % 2 != 0)); then
    print -r -- "replace_lines needs a file, a copy and pairs of lines" >&2

    exit 1
  fi

  local file_text original_line
  local -a file_lines
  local -A replacements=("${@[3,-1]}")
  local -i first_match last_match

  file_text="$(< "${1}")"
  file_lines=("${(@f)file_text}")

  for original_line in "${(@k)replacements}"; do
    # With no match, the last is 0 and the first is past the end.
    first_match=${file_lines[(ie)${original_line}]}
    last_match=${file_lines[(Ie)${original_line}]}

    if ((first_match != last_match)); then
      print -r -- "${1} needs this line once: ${original_line}" >&2

      exit 1
    fi

    file_lines[first_match]="${replacements[${original_line}]}"
  done

  if ! print -rl -- "${file_lines[@]}" > "${2}"; then
    exit 1
  fi

  return 0
}
