# Logs what happens, records why something failed, and runs logged build steps.

# The latest failure's message, for the daily job to send as its alert.
typeset -g last_error=""

# Records a failure's message, prints it for whoever's watching, and returns 1.
#
# - It must run in the main shell for last_error to reach an alert, as a value
#   set inside `$( )` is lost.
fail() {
  typeset -g last_error="$*"

  # Errors go to stderr, so they reach launchd's log and the terminal.
  print -r -u2 -- "pam-duo-macos-updater: ${last_error}"

  return 1
}

# Prints a line with the date, for the logs.
log() {
  print -r -- "$(date '+%F %T') $*"

  return 0
}

# Runs one build step with a clean environment, logging all of its output.
run_step() {
  if ((${#} < 3)); then
    fail "run_step needs a log, a folder and a command"

    return 1
  fi

  local log_file="${1}" directory="${2}"

  shift 2

  # Say what's running, so the log reads in order.
  print -r -- "+ $*" >> "${log_file}"

  # env -i stops settings such as CFLAGS or OPENSSL_CONF reaching the build;
  # the subshell keeps this script in its own folder.
  if ! (
    if ! cd "${directory}"; then
      exit 1
    fi

    env -i "HOME=${HOME}" "PATH=${CLEAN_PATH}" LC_ALL=C "$@"
  ) >> "${log_file}" 2>&1; then
    # Show the error here, so nobody has to go looking for it.
    tail -n "${SHOWN_BUILD_LOG_LINES}" "${log_file}" >&2
    fail "build step failed: $*; full log: ${log_file}"

    return 1
  fi

  return 0
}
