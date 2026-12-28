#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the script finds and loads every module, or stops before doing
# anything, then reads its options, runs one subcommand, and cleans up.
#
# - Every run is of a copy, with the scratch folder as its home. It's given a
#   subcommand that doesn't exist, which prints the usage and exits 2, or one
#   whose function the copy replaces.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/entry_point_helpers.zsh"
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"

# Checks that a run stopped at a module, before making any folder.
expect_stops_at() {
  if ((${#} != 2)); then
    print -r -- "expect_stops_at needs a check name and a module" >&2

    return 2
  fi

  expect_equal "${1}, status" "1" "${CALL_STATUS}"
  expect_contains "${1}, message" "couldn't load ${2}" "${CALL_OUTPUT}"
  expect_missing "${1}, usage" "Usage" "${CALL_OUTPUT}"
  expect_missing "${1}, cleanup" "build_dir" "${CALL_OUTPUT}"
  expect_equal "${1}, folders" "" \
    "$(print -r -- "${SANDBOX}"/home/*(ND))"

  return 0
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

# Tests the options, and what's refused.
test_options() {
  local copy="${SANDBOX}/copy"
  local script="${copy}/bin/pam-duo-macos-updater"

  describe "bin/pam-duo-macos-updater, reading options"
  make_stub_copy "${copy}" ""
  mkdir -- "${SANDBOX}/home"
  test_case "passes both options on, in either order"

  # When/Then - neither, one, then both
  call run_script "${script}" build
  expect_equal "neither" "build_or_rebuild: build false false" "${CALL_OUTPUT}"
  call run_script "${script}" rebuild --reinstall
  expect_equal "one" "build_or_rebuild: rebuild false true" "${CALL_OUTPUT}"
  call run_script "${script}" build --reinstall --ignore-moratorium
  expect_equal "both" "build_or_rebuild: build true true" "${CALL_OUTPUT}"

  test_case "refuses an unknown option or subcommand"

  # When/Then - nothing runs
  call run_script "${script}" status --force
  expect_equal "option's status" "2" "${CALL_STATUS}"
  expect_equal "option's output" \
    "pam-duo-macos-updater: unknown option: --force" "${CALL_OUTPUT}"
  call run_script "${script}" statuses
  expect_equal "subcommand's status" "2" "${CALL_STATUS}"
  expect_contains "subcommand's output" "Usage: " "${CALL_OUTPUT}"

  test_case "stops when it can't make its folders"

  # When/Then - a file is where its home should be
  rm -rf -- "${SANDBOX}/home"
  : > "${SANDBOX}/home"
  call run_script "${script}" status
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "pam-duo-macos-updater: couldn't create \
${SANDBOX}/home/.local/state/pam-duo-macos-updater" "${CALL_OUTPUT}"

  return 0
}

# Tests that each subcommand runs its own function, once.
test_subcommands() {
  local arguments subcommand
  local copy="${SANDBOX}/copy"
  local script="${copy}/bin/pam-duo-macos-updater"

  describe "bin/pam-duo-macos-updater, running a subcommand"
  make_stub_copy "${copy}" ""
  test_case "runs its function, and exits as it does"

  for subcommand in "${(@ko)SUBCOMMAND_FUNCTIONS}"; do
    # Given - what that function should be given
    case "${subcommand}" in
      build | rebuild)
        arguments=" ${subcommand} false false"
        ;;
      install)
        arguments=" ${script}"
        ;;
      *)
        arguments=""
        ;;
    esac

    # When - running it
    call run_script "${script}" "${subcommand}"

    # Then - it's the only one that ran
    expect_equal "${subcommand}'s status" "7" "${CALL_STATUS}"
    expect_equal "${subcommand}'s output" \
      "${SUBCOMMAND_FUNCTIONS[${subcommand}]}:${arguments}" "${CALL_OUTPUT}"
  done

  return 0
}

run_module_tests "entry point" \
  test_broken_modules \
  test_locations \
  test_modules \
  test_options \
  test_subcommands
exit "$?"
