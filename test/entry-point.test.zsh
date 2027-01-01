#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the script finds and loads every module, or stops before doing
# anything, then runs one subcommand, and cleans up.
#
# - test/entry-point-options.test.zsh has the options it reads.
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

# Tests a home folder that nothing can be added to.
test_no_folders() {
  local copy="${SANDBOX}/copy"

  describe "bin/pam-duo-macos-updater, with nowhere to keep anything"
  test_case "stops when it can't make its folders"

  # Given - a file where its home should be
  make_stub_copy "${copy}" ""
  : > "${SANDBOX}/home"

  # When/Then - it stops before the subcommand
  call run_script "${copy}/bin/pam-duo-macos-updater" status
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "pam-duo-macos-updater: couldn't create \
${SANDBOX}/home/.local/state/pam-duo-macos-updater" "${CALL_OUTPUT}"

  return 0
}

# Tests that the caller's PATH doesn't choose the tools.
test_path() {
  local copy="${SANDBOX}/copy" tools="${SANDBOX}/tools"
  local inherited_path="${SANDBOX}/tools:/usr/bin:/bin"

  describe "bin/pam-duo-macos-updater, given a PATH"
  test_case "never runs a tool from the caller's PATH"

  # Given - a fake of the mkdir the script calls, found first on that PATH
  make_stub_copy "${copy}" 'show_status() { print -r -- "${PATH}" }'
  mkdir -- "${SANDBOX}/home" "${tools}"
  print -rl -- '#!/bin/sh' "echo ran >> '${SANDBOX}/fake-ran'" \
    'exec /bin/mkdir "$@"' > "${tools}/mkdir"
  chmod 755 "${tools}/mkdir"
  call env "PATH=${inherited_path}" mkdir "${SANDBOX}/made"
  expect_equal "fake, called directly" "ran" \
    "$(read_if_present "${SANDBOX}/fake-ran")"
  rm -f -- "${SANDBOX}/fake-ran"

  # When - running the script with that PATH
  call env -i "HOME=${SANDBOX}/home" "PATH=${inherited_path}" /bin/zsh -f \
    "${copy}/bin/pam-duo-macos-updater" status

  # Then - the fake never ran, and nothing from the caller's PATH is left
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "fake" "" "$(read_if_present "${SANDBOX}/fake-ran")"
  expect_equal "path" "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin" \
    "${CALL_OUTPUT}"

  return 0
}

# Tests a call to run_subcommand that a change to main could get wrong.
test_subcommand_arguments() {
  local argument_list
  local copy="${SANDBOX}/copy"

  describe "run_subcommand"
  test_case "refuses the wrong number of arguments"

  for argument_list in "auto" "auto false false false"; do
    # Given - a run that calls it with too few, or too many
    make_stub_copy "${copy}" "show_status() { run_subcommand ${argument_list} }"

    # When - running it
    call run_script "${copy}/bin/pam-duo-macos-updater" status

    # Then - it says what it needs, and runs nothing
    expect_equal "${argument_list}, status" "1" "${CALL_STATUS}"
    expect_equal "${argument_list}, output" "pam-duo-macos-updater: \
run_subcommand needs a subcommand and two options" "${CALL_OUTPUT}"
  done

  test_case "needs a subcommand to read options for"

  # Given - a run that reads options with none
  make_stub_copy "${copy}" "show_status() { run_with_options }"

  # When/Then - it says so
  call run_script "${copy}/bin/pam-duo-macos-updater" status
  expect_equal "no subcommand, status" "1" "${CALL_STATUS}"
  expect_equal "no subcommand, output" "pam-duo-macos-updater: \
run_with_options needs a subcommand" "${CALL_OUTPUT}"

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
  test_no_folders \
  test_path \
  test_subcommand_arguments \
  test_subcommands
exit "$?"
