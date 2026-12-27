# Reads which files are staged, for `.githooks/pre-commit`, which sources it.

# Prints the staged regular files, NUL-separated, by their new mode.
#
# - test/pre-commit.test.zsh covers it.
#
# - A symlink passed to `prettier --write` by name made it exit 2, so every
#   commit adding one was refused, and a submodule's folder would have been
#   walked and its files rewritten. Only modes 100644 and 100755 are kept.
#
# - `--raw -z` gives `:old new old-sha new-sha status`, then one path, or two
#   for a rename or copy, of which the second is the new one.
read_staged_regular_files() {
  local -a raw_fields
  local raw_output new_mode
  local -i index=1

  if ! raw_output="$(git diff --cached --raw -z --diff-filter=ACMR)"; then
    return 1
  fi

  raw_fields=(${(0)raw_output})

  while ((index <= ${#raw_fields})); do
    new_mode="${${(z)raw_fields[index]}[2]}"

    if [[ ${${(z)raw_fields[index]}[5]} == [RC]* ]]; then
      index=$((index + 1))
    fi

    index=$((index + 1))

    if [[ ${new_mode} == 100(644|755) ]]; then
      print -rN -- "${raw_fields[index]}"
    fi

    index=$((index + 1))
  done

  return 0
}
