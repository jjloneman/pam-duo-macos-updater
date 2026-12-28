# Prints the versions, the daily job, and most problems needing attention.

# Prints the daily job's state, and warns if it isn't watching, returning 1 if
# so.
report_daily_job() {
  print -r -- "--- ${AGENT_LABEL}"

  # Each line of launchd's output worth showing is one tab in.
  launchctl print "${DOMAIN}/${AGENT_LABEL}" 2> /dev/null \
    | grep -E $'^\t(state|runs|last exit code) =' \
    | sed 's/^[[:space:]]*//'

  warn_if_unmonitored

  return "$?"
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
# read.
report_versions() {
  local -i failed=0

  # Report the module, which works with no network.
  if read_module_versions "${PAM_MODULE_PATH}"; then
    print -r -- "installed: OpenSSL ${module_openssl}, duo_unix ${module_duo}"
  else
    failed=1
  fi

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
  warn_if_series_ending

  return "${failed}"
}

# Prints the versions, the daily job, and most problems needing attention.
#
# - It doesn't check for a release that's no longer listed, which shows only
#   once the daily check finds it, in its log lines or as a standing alert.
#
# - It doesn't check for a missing ntfy topic file either, which shows only in
#   those log lines, and only when an alert was due.
#
# - Returns 1 for a failed lookup, an unreadable module, a daily job that has
#   stopped succeeding, a helper problem, or an install that never finished.
#
# - Standing alerts, a failed last run and OpenSSL's series ending are printed,
#   but don't change what it returns.
show_status() {
  local -i failed=0

  # A Mac with no module has nothing else to report.
  if [[ ! -e ${PAM_MODULE_PATH} ]]; then
    print -r -- "${PAM_MODULE_PATH} is not installed"

    return 0
  fi

  if ! report_versions; then
    failed=1
  fi

  if ! report_daily_job; then
    failed=1
  fi

  # Report a helper that's missing, unsafe, or different.
  if ! is_helper_current; then
    failed=1
  fi

  if [[ -e ${SWAPPED_FLAG} ]]; then
    print -r -- "WARNING: an install didn't finish, so test sudo now"
    failed=1
  fi

  report_standing_alerts

  return "${failed}"
}
