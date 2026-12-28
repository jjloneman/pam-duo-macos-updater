#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the script finds and loads every module, or stops before doing
# anything.
#
# - Each run uses a subcommand that doesn't exist, so the script loads its
#   modules, prints its usage and exits 2, with the scratch folder as its home.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"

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

# Checks that a run stopped at a module, before making any folder.
expect_stops_at() {
  if ((${#} != 2)); then
    print -r -- "expect_stops_at needs a check name and a module" >&2

    return 2
  fi

  expect_equal "${1}, status" "1" "${CALL_STATUS}"
  expect_contains "${1}, message" "couldn't load ${2}" "${CALL_OUTPUT}"
  expect_missing "${1}, usage" "Usage" "${CALL_OUTPUT}"
  expect_equal "${1}, folders" "" \
    "$(print -r -- "${SANDBOX}"/home/*(ND))"

  return 0
}

# Runs a copy of the script by the path given, from the root folder.
run_script() {
  if ((${#} != 1)); then
    print -r -- "run_script needs a script" >&2

    return 2
  fi

  (
    if ! cd /; then
      exit 9
    fi

    env -i "HOME=${SANDBOX}/home" /bin/zsh -f "${1}" no-such-command
  )

  return "$?"
}

# Tests a module that's there, but doesn't load.
test_broken_modules() {
  local copy="${SANDBOX}/copy"
  local script="${copy}/bin/pam-duo-macos-updater"

  mkdir -- "${SANDBOX}/home"
  describe "bin/pam-duo-macos-updater, with a broken module"
  test_case "stops at a module that's broken, or stops partway"

  # Given - a module with a syntax error
  copy_script "${copy}"
  print -r -- "if then" >> "${copy}/lib/durations.zsh"

  # When/Then - running it stops there
  call run_script "${script}"
  expect_stops_at "syntax error" "${copy}/lib/durations.zsh"

  # Given - a module that returns a failure
  copy_script "${copy}"
  print -r -- "return 3" >> "${copy}/lib/logging.zsh"

  # When/Then - running it stops there too
  call run_script "${script}"
  expect_stops_at "failed load" "${copy}/lib/logging.zsh"

  return 0
}

# Tests where the script can be run from.
test_locations() {
  local copy="${SANDBOX}/a copy"

  describe "bin/pam-duo-macos-updater, finding lib"
  test_case "works from another folder, and from a path with spaces"

  # Given - a copy whose path has a space
  copy_script "${copy}"

  # When - running it from the root folder
  call run_script "${copy}/bin/pam-duo-macos-updater"

  # Then - it gets as far as its usage
  expect_equal "status" "2" "${CALL_STATUS}"
  expect_contains "usage" "Usage: pam-duo-macos-updater" "${CALL_OUTPUT}"

  test_case "works through a link kept somewhere else"

  # Given - a link in a folder with no lib beside it
  mkdir -- "${SANDBOX}/links"
  ln -s "${copy}/bin/pam-duo-macos-updater" "${SANDBOX}/links/updater"

  # When - running the link
  call run_script "${SANDBOX}/links/updater"

  # Then - it finds the modules beside the real script
  expect_equal "status" "2" "${CALL_STATUS}"
  expect_missing "message" "couldn't load" "${CALL_OUTPUT}"

  return 0
}

# Tests that a missing module stops the script.
test_modules() {
  local module_file
  local copy="${SANDBOX}/copy"
  local -a module_files=("${REPO_ROOT}"/lib/*.zsh(N:t))
  local script="${copy}/bin/pam-duo-macos-updater"

  mkdir -- "${SANDBOX}/home"
  describe "bin/pam-duo-macos-updater, loading lib"
  test_case "needs every file in lib"

  # Given - at least one module
  expect_missing "modules" "none" "${module_files[1]:-none}"

  for module_file in "${module_files[@]}"; do
    # When - running a copy without one of them
    copy_script "${copy}"
    rm -f -- "${copy}/lib/${module_file}"
    call run_script "${script}"

    # Then - it stops there, so none is left out of the list it loads
    expect_stops_at "${module_file}" "${copy}/lib/${module_file}"
  done

  return 0
}

run_module_tests "entry point" \
  test_broken_modules \
  test_locations \
  test_modules
exit "$?"
