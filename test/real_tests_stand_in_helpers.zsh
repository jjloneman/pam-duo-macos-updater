# What the sandbox copy of `scripts/real-tests.zsh` finds in place of the real
# tool, sudo and boot ID.
#
# - Source this beside test/real_tests_helpers.zsh, which runs the copy that
#   make_script_copy here writes into the sandbox.
#
# - The played tool runs the real lib/install.zsh and a sandbox copy of the real
#   helper. Only sudo and the build are played.

# Text that would be private in a real run, planted where one could leak it.
typeset -gr PRIVATE_TEXT="api-canary.duo.test"

# Where the script's copy keeps its records and notes.
typeset -g RECORDS_DIR=""

# Writes the copies whose own lines name real paths, changed to use the
# sandbox's.
make_patched_copies() {
  local repo="${SANDBOX}/repo"

  typeset -g HELPER_PATH="${SANDBOX}/libexec/pam-duo-macos-updater-root"
  replace_lines "${REPO_ROOT}/lib/paths.zsh" "${repo}/lib/paths.zsh" \
    'typeset -gr CONFIRMED_FLAG="/var/run/pam-duo-macos-updater-confirmed"' \
    "typeset -gr CONFIRMED_FLAG=${(qq)CONFIRMED_FLAG}" \
    'typeset -gr HELPER_OWNER_MODE="root:755"' \
    "typeset -gr HELPER_OWNER_MODE=$(id -un):755" \
    'typeset -gr HELPER_PATH="/usr/local/libexec/pam-duo-macos-updater-root"' \
    "typeset -gr HELPER_PATH=${(qq)HELPER_PATH}" \
    'typeset -gr PAM_MODULE_PATH="/usr/local/lib/pam/pam_duo.so"' \
    "typeset -gr PAM_MODULE_PATH=${(qq)PAM_MODULE_PATH}"
  replace_lines "${REPO_ROOT}/scripts/real-tests.zsh" \
    "${repo}/scripts/real-tests.zsh" \
    'path=(/usr/bin /bin /usr/sbin /sbin)' \
    "path=(${(qq)SANDBOX}/script-tools /usr/bin /bin /usr/sbin /sbin)"
  chmod 755 "${repo}/scripts/real-tests.zsh"

  return 0
}

# Writes the tool the copy runs: the real install, with a build that only
# copies a module.
#
# - Its build log and its output hold what a real one could, so a record that
#   copied either would be caught.
make_played_tool() {
  {
    print -r -- '#!/bin/zsh -f'
    print -r -- 'emulate -R zsh'
    print -r -- 'setopt no_short_loops no_unset pipe_fail typeset_silent'
    print -r -- "path=(${(qq)SANDBOX}/tool-tools /usr/bin /bin /usr/sbin /sbin)"
    print -r -- 'typeset -gr LIB_DIR="${0:A:h:h}/lib"'
    print -r -- "typeset -gr PRIVATE_TEXT=${PRIVATE_TEXT}"
    print -r -- "typeset -gr SANDBOX=${(qq)SANDBOX}"
    typeset -f play_rebuild play_subcommand
    print -r -- 'play_subcommand "$@"'
    print -r -- 'exit "$?"'
  } > "${SANDBOX}/repo/bin/pam-duo-macos-updater"

  chmod 755 "${SANDBOX}/repo/bin/pam-duo-macos-updater"

  return 0
}

# Copies the script, what it loads and the helper into the sandbox, with an
# install that would succeed.
#
# - It takes how long the helper waits for its proof, in seconds. The usual one
#   is long enough that no slow machine reaches it.
make_script_copy() {
  local repo="${SANDBOX}/repo"

  typeset -g STATE_DIR="${SANDBOX}/home/.local/state/pam-duo-macos-updater"
  typeset -g RECORDS_DIR="${STATE_DIR}/real-tests"
  mkdir -p -- "${repo}"/{bin,libexec,scripts} "${SANDBOX}/temporary" \
    "${SANDBOX}/home/Library/Logs/pam-duo-macos-updater" "${RECORDS_DIR}"
  cp -R -- "${REPO_ROOT}/lib" "${repo}/lib"
  cp -R -- "${REPO_ROOT}/scripts/real-tests" "${repo}/scripts/real-tests"
  prepare_install
  make_helper_copy "${SANDBOX}/libexec" \
    'typeset -gri CONFIRM_TIMEOUT_SECONDS=180' \
    "typeset -gri CONFIRM_TIMEOUT_SECONDS=${1:-50}"

  # The helper's wait has to take real time here.
  rm -f -- "${SANDBOX}/tools/sleep"
  chmod 755 "${SANDBOX}/libexec"
  cp -p -- "${SANDBOX}/libexec/pam-duo-macos-updater-root" "${repo}/libexec/"
  cp -p -- "${PAM_MODULE_PATH}" "${PAM_MODULE_PATH}.before-tests"
  make_patched_copies
  make_script_tools
  make_played_tool
  set_pushes approve approve

  return 0
}

# Writes the tools the script itself may find first: a boot ID, and refusals of
# what it must never run.
make_script_tools() {
  local refused_tool

  mkdir -p -- "${SANDBOX}"/{script-tools,tool-tools}
  print -rl -- '#!/bin/sh' "cat ${(qq)SANDBOX}/boot-session" \
    > "${SANDBOX}/script-tools/sysctl"

  for refused_tool in launchctl sudo; do
    print -rl -- '#!/bin/sh' \
      "echo \"${refused_tool} \$*\" >> ${(qq)SANDBOX}/script-misuse" 'exit 97' \
      > "${SANDBOX}/script-tools/${refused_tool}"
  done

  {
    print -r -- '#!/bin/zsh -f'
    print -r -- "typeset -gr SANDBOX=${(qq)SANDBOX}"
    typeset -f play_push play_sudo
    print -r -- 'play_sudo "$@"'
    print -r -- 'exit "$?"'
  } > "${SANDBOX}/tool-tools/sudo"

  chmod 755 "${SANDBOX}"/{script-tools,tool-tools}/*
  print -r -- "AAAA-1111" > "${SANDBOX}/boot-session"

  return 0
}

# Plays one push: `approve`, `deny`, or `wait` until something stops it.
#
# - A wait also ends with the sandbox, so a failed test leaves nothing running.
play_push() {
  case "${1}" in
    approve)
      return 0
      ;;
    wait)
      while [[ -e ${SANDBOX}/pushes ]]; do
        sleep 1
      done

      return 1
      ;;
    *)
      return 1
      ;;
  esac
}

# Plays `rebuild`: a build log, then the real install.
play_rebuild() {
  local log_file

  log_file="${LOG_DIR}/build-$(date +%Y%m%d-%H%M%S).log"

  # A real build takes far longer than a second, so its log's name is new.
  while [[ -e ${log_file} ]]; do
    sleep 0.1
    log_file="${LOG_DIR}/build-$(date +%Y%m%d-%H%M%S).log"
  done

  print -r -- "built in ${HOME} for ${PRIVATE_TEXT}" > "${log_file}"
  print -r -- "Ready: nothing. Build log: ${log_file} ${PRIVATE_TEXT}"

  # A different module each time, as a real build's file is a new one.
  date +%s > "${SANDBOX}/new.so"
  install_module "${SANDBOX}/new.so" "${log_file}"

  return "$?"
}

# Plays the tool's subcommands that the script runs.
play_subcommand() {
  local module_name

  zmodload zsh/system

  for module_name in durations install logging paths reports standing_problems \
    terminal; do
    source "${LIB_DIR}/${module_name}.zsh"
  done

  is_touch_id_kept_out() {
    return 0
  }

  sha256_of() {
    shasum -a 256 "${1}" | cut -d ' ' -f 1
  }

  case "${1}" in
    build)
      print -r -- "Built and verified. Nothing was installed."
      ;;
    rebuild)
      play_rebuild
      ;;
    *)
      : >> "${BUILD_LOCK_FILE}"
      warn_if_install_unfinished
      ;;
  esac

  return "$?"
}

# Plays sudo, with what each push gets from the `pushes` file.
play_sudo() {
  local -a pushes

  pushes=(${(f)"$(< "${SANDBOX}/pushes")"})
  print -r -- "sudo ${1}" >> "${SANDBOX}/sudo-calls"

  case "${1}" in
    -A)
      if play_push "${pushes[2]}"; then
        shift
        "$@"

        return "$?"
      fi

      print -r -u2 -- "sudo: a password is required, says ${HOME}"

      return 1
      ;;
    -n)
      if [[ ${pushes[1]} == forget ]]; then
        print -r -u2 -- "sudo: a password is required"

        return 1
      fi

      # The helper takes this process over, so this is its ID too.
      print -r -- "${$}" > "${SANDBOX}/helper-pid"
      shift
      exec "$@"
      ;;
    -v)
      play_push "${pushes[1]/#forget/approve}"
      ;;
    *) ;;
  esac

  return "$?"
}

# Sets what each of an install's two pushes gets.
#
# - It takes `approve`, `deny` or `wait` for each, or `forget` for a first one
#   that's approved but not kept.
set_pushes() {
  print -rl -- "${1}" "${2}" > "${SANDBOX}/pushes"

  return 0
}
