# Prints the versions, the daily job, and every problem needing a person.

# Prints the daily job's state, if launchd has it.
report_daily_job() {
  print -r -- "--- ${AGENT_LABEL}"

  # Each line of launchd's output worth showing is one tab in.
  launchctl print "${DOMAIN}/${AGENT_LABEL}" 2> /dev/null \
    | grep -E $'^\t(state|runs|last (exit code|terminating signal)) =' \
    | sed 's/^[[:space:]]*//'

  return 0
}

# Prints the alerts still standing, and the end of the daily job's log.
report_standing_alerts() {
  local marker

  for marker in "${STATE_DIR}"/alerted-*(N); do
    print -r -- "ALERT standing: ${${marker:t}/alerted-/}"
  done

  print -r -- "--- ${LOG_DIR}/check.log"
  tail -n "${SHOWN_CHECK_LOG_LINES}" "${LOG_DIR}/check.log" 2> /dev/null

  return 0
}

# Prints what's installed and what's available, returning 1 if either can't be
# read, or an installed release is no longer listed.
report_versions() {
  # Report the module, which works with no network. The lookup reads it too, so
  # stop here rather than give the same reason twice.
  if ! read_module_versions "${PAM_MODULE_PATH}"; then
    return 1
  fi

  print -r -- "installed: OpenSSL ${module_openssl}, duo_unix ${module_duo}"

  # Report what's available, which needs the network.
  if ! load_release_state "$(moratorium_cutoff)"; then
    return 1
  fi

  if ! choose_targets; then
    return 1
  fi

  print -r -- "newest allowed: OpenSSL ${target_openssl}," \
    "duo_unix ${target_duo}"
  report_held_releases

  warn_if_release_removed

  return "$?"
}

# Prints the versions, the daily job, and every problem needing a person.
#
# - Returns 1 for anything it couldn't read, and for each problem that counts,
#   which docs/references/exit-codes.md lists.
#
# - Standing alerts are printed, but don't change what it returns, as one can
#   outlive its problem.
#
# - It doesn't check for a missing ntfy topic file, which goes unnoticed until
#   an alert is due. The daily check then fails, and that counts.
show_status() {
  local -i failed=0

  # A Mac that doesn't use Duo has nothing else to report.
  if ! is_duo_expected; then
    print -r -- "${PAM_MODULE_PATH} is not installed"

    return 0
  fi

  # What needs no network comes first, so a slow lookup doesn't hold it up.
  report_daily_job

  if ! report_local_problems; then
    failed=1
  fi

  # A missing module was just reported, and has no versions to read.
  if [[ -e ${PAM_MODULE_PATH} ]]; then
    if ! report_versions; then
      failed=1
    fi
  fi

  report_standing_alerts

  return "${failed}"
}
