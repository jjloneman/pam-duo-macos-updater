# Sends alerts to the owner's phone through ntfy.

# Sends an alert, repeating it only after the given interval until it clears.
#
# - A failed send is an error, so a dead alert path can't look like all clear.
#
# - Never put anything sensitive in a message: the topic is on a public server.
#
# - Each problem's marker file in STATE_DIR holds when it last alerted.
alert() {
  if ((${#} != 3)); then
    fail "alert needs a problem, a message and an interval"

    return 1
  fi

  local problem="${1}" message="${2}" interval="${3}"
  local marker="${STATE_DIR}/alerted-${problem}"

  # Log every alert, even one not resent, so the log shows what's standing.
  log "alert ${problem}: ${message}"

  # Stay quiet if this problem alerted recently enough.
  if [[ -r ${marker} ]]; then
    if (($(date +%s) - $(< "${marker}") < interval)); then
      return 0
    fi
  fi

  if [[ ! -r ${TOPIC_FILE} ]]; then
    fail "can't send alert: ${TOPIC_FILE} is missing"

    return 1
  fi

  # -f turns an HTTP error into a failure; retry a brief network problem.
  if ! curl -fsS --retry "${NETWORK_RETRIES}" \
    --max-time "${ALERT_TIMEOUT_SECONDS}" -H "Title: Duo sudo module" \
    -d "${message}" "${NTFY_URL}/$(< "${TOPIC_FILE}")" > /dev/null; then
    fail "can't send alert through ntfy: ${message}"

    return 1
  fi

  # Record the send only once it worked, so a failed one is retried.
  date +%s > "${marker}"

  return "$?"
}
