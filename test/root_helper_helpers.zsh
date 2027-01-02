# What the tests of the root-owned helper share: a sandbox copy of it to run,
# and checks of what each run left.
#
# - Set REPO_ROOT and source test/module_helpers.zsh before this. It also needs
#   test/replace_line_helpers.zsh, and test/tool_helpers.zsh for the stand-in
#   tools the copy runs.
#
# - The copy runs as this user, on files in the sandbox. Every line that names
#   a real path is replaced whole, and one that isn't there exactly as written
#   here stops the test file before anything runs.
#
# - The helper is always started with `&`, as the script starts it, so it begins
#   with INT and QUIT ignored here too.

# What the last helper run printed, on stdout and stderr, and returned.
typeset -g HELPER_OUTPUT=""
typeset -gi HELPER_STATUS=0

# Removes what the real helper keeps in /var/run, as a restart does.
#
# - It reads the helper itself for those names, so a marker moved back there is
#   removed here too.
empty_run_folder() {
  local setting_name
  local -a setting_names

  setting_names=(${(f)"$(sed -nE \
    's#^typeset -gr ([A-Z_]+)="/var/run/.*#\1#p' \
    "${REPO_ROOT}/libexec/pam-duo-macos-updater-root")"})

  # Finding none would make this do nothing, and the test would still pass.
  if ((${#setting_names} == 0)); then
    print -r -- "the helper names nothing in /var/run" >&2

    exit 1
  fi

  for setting_name in "${setting_names[@]}"; do
    rm -f -- "${(P)setting_name}"
  done

  return 0
}

# Checks that a run used its stand-ins as meant, and that zsh didn't warn about
# a variable's scope in what the run printed, which the test runner can't see.
expect_clean_run() {
  if ((${#} != 1)); then
    print -r -- "expect_clean_run needs what the run printed" >&2

    return 2
  fi

  expect_equal "misused stand-ins" "" "$(read_if_present "${SANDBOX}/misuse")"
  expect_missing "new globals" "created globally" "${1}"
  expect_missing "changed globals" "set in enclosing scope" "${1}"

  return 0
}

# Checks what the live module, the one kept as previous and the swapped marker
# hold, or `none` for a file that's gone.
expect_files() {
  if ((${#} != 3)); then
    print -r -- "expect_files needs three files' text" >&2

    return 2
  fi

  expect_equal "live module" "${1}" "$(read_or_none "${PAM_MODULE_PATH}")"
  expect_equal "previous module" "${2}" \
    "$(read_or_none "${PAM_MODULE_PATH}.previous")"
  expect_equal "swapped marker" "${3}" "$(read_or_none "${SWAPPED_FLAG}")"

  return 0
}

# Checks that nothing is left over: no staged module, and no proof.
expect_no_leftovers() {
  expect_equal "staged module" "none" "$(read_or_none "${PAM_MODULE_PATH}.new")"
  expect_equal "proof marker" "none" "$(read_or_none "${CONFIRMED_FLAG}")"

  return 0
}

# Checks how a helper run ended, and what it left.
#
# - It takes the exit status, then what expect_files does.
expect_outcome() {
  if ((${#} != 4)); then
    print -r -- "expect_outcome needs a status and three files' text" >&2

    return 2
  fi

  expect_equal "status" "${1}" "${HELPER_STATUS}"
  expect_files "${@[2,-1]}"

  return 0
}

# Runs the helper on the new module, as the script would.
install_new_module() {
  local checksum_line

  checksum_line="$(shasum -a 256 "${SANDBOX}/new.so")"
  run_helper "${SANDBOX}/new.so" "${checksum_line%% *}" run.1

  return "$?"
}

# Leaves the sandbox as an install that never finished would.
leave_unfinished_install() {
  print -r -- "unproven" > "${PAM_MODULE_PATH}"
  print -r -- "old" > "${PAM_MODULE_PATH}.previous"
  print -r -- "run.0" > "${SWAPPED_FLAG}"

  return 0
}

# Copies the helper into a folder of the sandbox, changed to use the sandbox.
#
# - It takes the folder, then pairs of further lines to replace.
#
# - The copy keeps the helper's file name, which coverage uses.
make_helper_copy() {
  if ((${#} % 2 != 1)); then
    print -r -- "make_helper_copy needs a folder, then pairs of lines" >&2

    return 2
  fi

  local helper_copy="${1}/pam-duo-macos-updater-root" helper_text

  use_helper_paths
  mkdir -p -- "${1}"

  # A pair given here wins over the usual one for the same line.
  replace_lines "${REPO_ROOT}/libexec/pam-duo-macos-updater-root" \
    "${helper_copy}" "${(@kv)HELPER_REPLACEMENTS}" "${@[2,-1]}"
  chmod 755 "${helper_copy}"

  # Leave out the sandbox's own path, comments, the line that sets `path`, and
  # the one coverage adds, which names its trace file.
  helper_text="$(< "${helper_copy}")"

  if print -r -- "${helper_text//${SANDBOX}/}" \
    | grep -vE '^[[:space:]]*#|^path=|COVERAGE_TRACE_FD' \
    | grep -E '/(Library|etc|private|usr|var)/' >&2; then
    print -r -- "the lines above still name real paths" >&2

    exit 1
  fi

  return 0
}

# Sets up an install that would succeed once approved, with no faults.
prepare_install() {
  rm -rf -- "${SANDBOX:?}"/{calls-*,denied,faults,misuse,second-*,ssl}(N)
  rm -f -- "${PAM_MODULE_PATH:?}"{,.new,.previous} \
    "${CONFIRMED_FLAG}" "${SWAPPED_FLAG}"

  if [[ ! -e ${SANDBOX}/tools ]]; then
    make_stand_in_tools
    make_helper_copy "${SANDBOX}/libexec"
  fi

  print -r -- "old" > "${PAM_MODULE_PATH}"
  print -r -- "new" > "${SANDBOX}/new.so"
  print -r -- "failmode = secure" > "${SANDBOX}/pam_duo.conf"
  chmod 600 "${SANDBOX}/pam_duo.conf"
  print -r -- "auth sufficient ${PAM_MODULE_PATH}" > "${SANDBOX}/sudo_local"
  mkdir -- "${SANDBOX}/ssl"
  chmod 755 "${SANDBOX}/ssl"
  : > "${SANDBOX}/faults"

  return 0
}

# Prints a file, or `none` if it isn't there.
read_or_none() {
  if [[ ! -e ${1:?} ]]; then
    print -r -- "none"

    return 0
  fi

  cat -- "${1}"

  return "$?"
}

# Runs the helper's copy to its end, keeping its output and status.
#
# - `exec` keeps the process ID the launcher wrote down, so a stand-in can send
#   the helper a signal.
run_helper() {
  local helper_output
  local -i helper_status

  /bin/zsh -fc 'print -r -- "${$}" > "${1}"; shift; exec "$@"' launcher \
    "${SANDBOX}/helper-pid" "${SANDBOX}/libexec/pam-duo-macos-updater-root" \
    "$@" > "${SANDBOX}/helper-output" 2>&1 < /dev/null &
  wait "$!"
  helper_status="$?"
  helper_output="$(< "${SANDBOX}/helper-output")"
  typeset -g HELPER_OUTPUT="${helper_output}"
  typeset -gi HELPER_STATUS="${helper_status}"

  expect_clean_run "${HELPER_OUTPUT}"

  return 0
}

# Points the helper's settings at the sandbox, by the whole line each is on.
use_helper_paths() {
  typeset -g LOCK_FILE="${SANDBOX}/lock"
  typeset -gA HELPER_REPLACEMENTS=(
    'path=(/usr/bin /bin /usr/sbin /sbin)'
    "path=(${(qq)SANDBOX}/tools /usr/bin /bin /usr/sbin /sbin)"
    'typeset -gri CONFIRM_TIMEOUT_SECONDS=180'
    'typeset -gri CONFIRM_TIMEOUT_SECONDS=3'
    'typeset -gr CONFIRMED_FLAG="/var/run/pam-duo-macos-updater-confirmed"'
    "typeset -gr CONFIRMED_FLAG=${(qq)CONFIRMED_FLAG}"
    'typeset -gr DUO_CONFIG="/etc/duo/pam_duo.conf"'
    "typeset -gr DUO_CONFIG=${(qq)SANDBOX}/pam_duo.conf"
    'typeset -gr LOCK_FILE="/var/run/pam-duo-macos-updater.lock"'
    "typeset -gr LOCK_FILE=${(qq)LOCK_FILE}"
    'typeset -gr OPENSSL_DIRECTORY="/etc/duo/ssl"'
    "typeset -gr OPENSSL_DIRECTORY=${(qq)SANDBOX}/ssl"
    'typeset -gr PAM_CONFIG="/etc/pam.d/sudo_local"'
    "typeset -gr PAM_CONFIG=${(qq)SANDBOX}/sudo_local"
    'typeset -gr PAM_MODULE_PATH="/usr/local/lib/pam/pam_duo.so"'
    "typeset -gr PAM_MODULE_PATH=${(qq)PAM_MODULE_PATH}"
    '  if ((EUID != 0)); then' '  if ((0 != 0)); then'
  )

  return 0
}
