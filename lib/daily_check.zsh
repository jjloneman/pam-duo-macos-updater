# Compares the module with the latest releases, for the daily check, and alerts
# about each problem found.
#
# - Each `alert_if_*` function handles one problem: it alerts while the problem
#   stands, forgets the alert once it's over, and returns 1 only when an alert
#   couldn't be sent.

# Alerts if the root-owned helper is missing, unsafe or different.
#
# - A helper that differs may be a pending change, or tampering.
#
# - is_helper_current says why through last_error, so nothing else may call
#   `fail` between it and the alert.
alert_if_helper_problem() {
  if is_helper_current; then
    rm -f "${STATE_DIR}/alerted-helper-problem"

    return 0
  fi

  alert helper-problem "${last_error}" "${REALERT_SECONDS}"

  return "$?"
}

# Alerts if an install never finished, which may need a person to look.
#
# - The marker alone says so, as this run holds the lock, so no other install of
#   this user's can still be going.
alert_if_install_interrupted() {
  if [[ ! -e ${SWAPPED_FLAG} ]]; then
    rm -f "${STATE_DIR}/alerted-install-interrupted"

    return 0
  fi

  alert install-interrupted "An install didn't finish: run \
pam-duo-macos-updater status, then test sudo" "${REALERT_SECONDS}"

  return "$?"
}

# Alerts if an installed release is no longer listed, as it may have been pulled
# for a serious reason.
alert_if_release_removed() {
  if are_releases_listed; then
    rm -f "${STATE_DIR}/alerted-release-removed"

    return 0
  fi

  local openssl_text="OpenSSL ${installed_openssl} (${openssl_listed})"
  local duo_text="duo_unix ${installed_duo} (${duo_listed})"

  alert release-removed \
    "A release in use is no longer listed: ${openssl_text}, ${duo_text}" \
    "${REALERT_SECONDS}"

  return "$?"
}

# Alerts in plenty of time about moving to the next OpenSSL series.
alert_if_series_ending() {
  if ! is_series_ending "${OPENSSL_SUPPORT_WARNING_DAYS}"; then
    rm -f "${STATE_DIR}/alerted-series-ending"

    return 0
  fi

  local ends_text="OpenSSL ${OPENSSL_SERIES} support ends"

  alert series-ending "${ends_text} ${OPENSSL_SUPPORT_ENDS}: choose its \
successor in pam-duo-macos-updater" "${REALERT_SECONDS}"

  return "$?"
}

# Alerts if a release is ready to install.
#
# - The versions are in the alert's name, so a newer release alerts right away
#   rather than waiting out the repeat interval of the one before it.
alert_if_update_ready() {
  local marker
  local ready_problem="update-ready-${target_openssl}-${target_duo}"

  # Forget alerts about any other versions, which no longer apply.
  for marker in "${STATE_DIR}"/alerted-update-ready-*(N); do
    if [[ ${marker:t} != "alerted-${ready_problem}" ]]; then
      rm -f -- "${marker}"
    fi
  done

  if ! is_update_ready; then
    rm -f "${STATE_DIR}/alerted-${ready_problem}"

    return 0
  fi

  alert "${ready_problem}" \
    "$(describe_targets). Run update; approve 2 pushes." "${REALERT_SECONDS}"

  return "$?"
}

# Waits for a running update to end, then checks.
#
# - Nothing is read before then, as what's read in the middle of an update would
#   soon be wrong.
check_in_turn() {
  if ! take_lock "${CHECK_LOCK_WAIT_SECONDS}"; then
    return 1
  fi

  check_versions

  return "$?"
}

# Compares the module with the latest releases, and alerts about what's found.
#
# - Returns 1 for a missing module, a failed lookup, or an alert that couldn't
#   be sent, but only once every alert has been tried.
#
# - It must run in the main shell, as run_daily_check sends last_error when it
#   fails.
check_versions() {
  local alert_step
  local -i failed=0

  # A missing module means sudo isn't protected as expected, so don't skip it.
  if [[ ! -e ${PAM_MODULE_PATH} ]]; then
    fail "${PAM_MODULE_PATH} is missing, so Duo can't be approving sudo"

    return 1
  fi

  if ! load_release_state "$(moratorium_cutoff)"; then
    return 1
  fi

  if ! choose_targets; then
    return 1
  fi

  for alert_step in alert_if_install_interrupted alert_if_release_removed \
    alert_if_helper_problem alert_if_series_ending; do
    if ! "${alert_step}"; then
      failed=1
    fi
  done

  # Log what's waiting out the moratorium.
  report_held_releases

  if ! alert_if_update_ready; then
    failed=1
  fi

  return "${failed}"
}

# Runs the daily check, and alerts if the check itself fails.
run_daily_check() {
  # Note when this started, as launchd's log has no timestamps of its own.
  log "check starting"

  if ! check_in_turn; then
    # Record the failure for `auto` and `status`, as launchd may not keep its
    # own record once the Mac restarts or the job is loaded again.
    touch "${STATE_DIR}/last-check-failure"

    # Alert with why, at most daily, and fail so launchd records it too.
    alert check-failed "Daily check failed: ${last_error}" \
      "${REALERT_FAILURE_SECONDS}"

    return 1
  fi

  # It worked, so any earlier failure is over, and so is its alert.
  rm -f "${STATE_DIR}"/{alerted-check-failed,last-check-failure}

  # Record the success, which `auto` and `status` use to spot a dead job.
  date +%s > "${STATE_DIR}/last-check-success"
  log "check finished"

  return "$?"
}
