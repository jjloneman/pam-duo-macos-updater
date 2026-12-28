#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves what the script's own shell must get right for its modules: the lock,
# the cleanup, and that together the modules define everything they call, once.
#
# - Each run is of a copy whose `status` or `check` is replaced by a scenario.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/entry_point_helpers.zsh"
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"

# Loads every module as the script does, then lists the functions they call that
# no module, nor the script, defines.
#
# - zsh prints a loaded function one command a line, so a call is a name with an
#   underscore at the start of a line, or of a `$( )`.
list_undefined_calls() {
  HOME="${SANDBOX}" /bin/zsh -fc '
    for module_file in "${1}"/lib/*.zsh; do
      if ! source "${module_file}"; then
        exit 1
      fi
    done

    source =(sed "/^for module_name/,/^done/d; /^main /,\$d" \
      "${1}/bin/pam-duo-macos-updater")

    call_start="(^[[:space:]]+(if |elif |while )?(! )?|\\$\()"
    name_pattern="[a-z0-9]+(_[a-z0-9]+)+"

    functions | grep -oE "${call_start}${name_pattern}( |\$)" \
      | grep -oE "${name_pattern}" | sort -u | while read -r called_name; do
      if (( ! ${+functions[${called_name}]} )); then
        print -r -- "${called_name}"
      else
        print -r -- "defined" >&2
      fi
    done' list_undefined_calls "${REPO_ROOT}" 2> "${SANDBOX}/defined"

  return "$?"
}

# Tests that the build's folder goes when the script ends, and nothing else.
test_cleanup() {
  local copy="${SANDBOX}/copy"
  local script="${copy}/bin/pam-duo-macos-updater"
  local state_dir="${SANDBOX}/home/.local/state/pam-duo-macos-updater"

  describe "bin/pam-duo-macos-updater, cleaning up"
  test_case "removes the build's folder once, as the script itself exits"

  # Given - a run that makes one, then has a subshell exit
  make_stub_copy "${copy}" 'show_status() {
    make_build_dir
    (exit 0)
    print -r -- "$(print -r -- subshell) ${build_dir:h}"
    if [[ -d ${build_dir} ]]; then
      print -r -- "still there"
    fi
    return 3
  }'

  # When - running it
  call run_script "${script}" status

  # Then - it was there until the end, and the exit status is kept
  expect_equal "status" "3" "${CALL_STATUS}"
  expect_equal "output" "subshell ${state_dir}
still there" "${CALL_OUTPUT}"
  expect_equal "state" "" "$(print -r -- "${state_dir}"/*(N:t))"

  return 0
}

# Tests that a folder that isn't a build's is never removed.
test_cleanup_limits() {
  local copy="${SANDBOX}/copy"

  describe "bin/pam-duo-macos-updater, given another folder"
  test_case "leaves any other folder alone"

  # Given - a run that has been given one that isn't a build's
  mkdir -- "${SANDBOX}/precious"
  make_stub_copy "${copy}" "show_status() {
    typeset -g build_dir='${SANDBOX}/precious'
  }"

  # When/Then - it's still there after a run
  call run_script "${copy}/bin/pam-duo-macos-updater" status
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "folder" "precious" "$(print -r -- "${SANDBOX}"/precious(N:t))"

  return 0
}

# Tests that the modules fit together.
test_functions() {
  local -a script_files=("${REPO_ROOT}"/{bin/pam-duo-macos-updater,lib/*.zsh})

  describe "bin/pam-duo-macos-updater and lib"
  test_case "define each function once, so none replaces another"

  # When/Then - no name is defined twice, zshexit included
  expect_equal "repeated" "" \
    "$(cat -- "${script_files[@]}" | grep -oE '^[A-Za-z0-9_-]+\(\)' | sort \
      | uniq -d)"
  expect_equal "zshexit" "1" \
    "$(cat -- "${script_files[@]}" | grep -c '^zshexit()')"

  test_case "define every function they call"

  # When - looking up each one
  call list_undefined_calls

  # Then - none is missing, and the search did find calls
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "missing" "" "${CALL_OUTPUT}"
  expect_contains "found" "defined" "$(read_if_present "${SANDBOX}/defined")"

  return 0
}

# Tests that only one run at a time holds the lock.
test_lock() {
  local copy="${SANDBOX}/copy"
  local script="${copy}/bin/pam-duo-macos-updater"

  describe "take_lock"
  test_case "refuses a second run until the first ends"

  # Given - a run that starts another while it holds the lock
  make_stub_copy "${copy}" 'run_daily_check() {
    if take_lock; then
      print -r -- "second got it"
    else
      return 1
    fi
  }
  show_status() {
    if take_lock; then
      print -r -- "first got it"
    fi

    /bin/zsh -f "${SCRIPT_PATH}" check
    print -r -- "second ended with $?"
  }'

  # When - running it
  call run_script "${script}" status

  # Then - only the first got it
  expect_equal "output" "first got it
pam-duo-macos-updater: another pam-duo-macos-updater is already running
second ended with 1" "${CALL_OUTPUT}"

  # When/Then - with the first gone, another run gets it
  call run_script "${script}" check
  expect_equal "later" "second got it" "${CALL_OUTPUT}"

  return 0
}

# Tests a lock that can't be made.
test_lock_file() {
  local copy="${SANDBOX}/copy"
  local state_dir="${SANDBOX}/home/.local/state/pam-duo-macos-updater"

  describe "take_lock, with nowhere to put it"
  test_case "says when it can't make the lock's file"

  # Given - a state folder nothing can be added to
  make_stub_copy "${copy}" 'run_daily_check() { take_lock }'
  mkdir -p "${state_dir}" "${SANDBOX}/home/Library/Logs/pam-duo-macos-updater"
  chmod 555 "${state_dir}"

  # When/Then - it fails, naming the file
  call run_script "${copy}/bin/pam-duo-macos-updater" check
  chmod 755 "${state_dir}"
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "couldn't create the lock file ${state_dir}/lock" \
    "${CALL_OUTPUT}"

  return 0
}

run_module_tests "entry point shell" \
  test_cleanup \
  test_cleanup_limits \
  test_functions \
  test_lock \
  test_lock_file
exit "$?"
