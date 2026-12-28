# What the tests of the whole script share: copies of it to change and run.
#
# - Set REPO_ROOT before calling these, and source test/module_helpers.zsh too.

# What each subcommand runs, replaced in a copy by a line saying so.
typeset -grA SUBCOMMAND_FUNCTIONS=(
  auto update_if_ready
  build build_or_rebuild
  check run_daily_check
  install install_agent
  install-helper install_helper
  rebuild build_or_rebuild
  status show_status
)

# Copies the script and its modules into a folder.
copy_script() {
  if ((${#} != 1)); then
    print -r -- "copy_script needs a folder" >&2

    return 2
  fi

  rm -rf -- "${1:?}"

  if ! mkdir -- "${1}"; then
    return 1
  fi

  cp -R -- "${REPO_ROOT}/bin" "${REPO_ROOT}/lib" "${1}"

  return "$?"
}

# Copies the script with every subcommand replaced, and adds the code given.
#
# - It goes at the end of the last module loaded, so it wins over the others.
make_stub_copy() {
  if ((${#} != 2)); then
    print -r -- "make_stub_copy needs a folder and code" >&2

    return 2
  fi

  local subcommand_function

  copy_script "${1}"

  for subcommand_function in "${(@uv)SUBCOMMAND_FUNCTIONS}"; do
    print -r -- "${subcommand_function}() {
      print -r -- \"${subcommand_function}:\" \"\$@\"
      return 7
    }"
  done >> "${1}/lib/verify.zsh"

  print -r -- "${2}" >> "${1}/lib/verify.zsh"

  return "$?"
}

# Runs a copy of the script by the path given, from the root folder.
#
# - It takes the arguments too, or uses a subcommand that doesn't exist.
run_script() {
  if ((${#} == 0)); then
    print -r -- "run_script needs a script" >&2

    return 2
  fi

  local script="${1}"

  shift

  if ((${#} == 0)); then
    set -- no-such-command
  fi

  (
    if ! cd /; then
      exit 9
    fi

    env -i "HOME=${SANDBOX}/home" /bin/zsh -f "${script}" "$@"
  )

  return "$?"
}
