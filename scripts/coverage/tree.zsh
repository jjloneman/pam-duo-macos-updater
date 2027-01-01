# Copies the tree, for a tool that changes the code it tests.
#
# - Sourced by `scripts/coverage.zsh` and `scripts/mutate.zsh`, which both run
#   from the repo root.

# Copies the tree to the scratch folder, linking node_modules rather than it.
#
# - In a git checkout, only the files git tracks or would add are copied, so
#   ignored folders aren't. A deleted file git still tracks is skipped.
copy_tree() {
  if ((${#} != 1)); then
    print -r -- "copy_tree needs a folder" >&2

    return 2
  fi

  local listing tree_file
  local -a tree_files=(.)

  # -z keeps names git would otherwise quote, such as non-ASCII ones.
  if listing="$(git ls-files -z -co --exclude-standard 2> /dev/null)"; then
    tree_files=()

    for tree_file in ${(0)listing}; do
      if [[ -e ${tree_file} ]]; then
        tree_files+=("./${tree_file}")
      fi
    done
  fi

  if ! /usr/bin/tar -c -f - --exclude ./.git --exclude ./node_modules \
    "${tree_files[@]}" | /usr/bin/tar -x -f - -C "${1}"; then
    print -r -- "could not copy the tree to ${1}" >&2

    return 1
  fi

  if [[ -d node_modules ]]; then
    if ! ln -s "${PWD}/node_modules" "${1}/node_modules"; then
      print -r -- "could not link node_modules" >&2

      return 1
    fi
  fi

  return 0
}
