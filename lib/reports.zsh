# Reports how an install ended, and which releases are being held back.

# Prints one release if it's newer than what's going to be installed.
#
# - It takes the product, newest release, when that was published, and the
#   target.
report_held_release() {
  if ((${#} != 4)); then
    fail "report_held_release needs a name, release, time and target"

    return 1
  fi

  local eligible_on
  local name="${1}" latest="${2}" published="${3}" target="${4}"

  # Nothing is being held back if the target is already the newest.
  if is-at-least "${latest}" "${target}"; then
    return 0
  fi

  # date -r reads seconds since the epoch; -v adds the waiting period.
  eligible_on="$(date -r "${published}" -v "+${MORATORIUM_DAYS}d" +%F)"

  print -r -- "${name} ${latest} is held by the" \
    "${MORATORIUM_DAYS}-day moratorium until ${eligible_on}."

  return 0
}

# Prints any newer release that's still waiting out the moratorium.
report_held_releases() {
  report_held_release OpenSSL "${latest_openssl}" \
    "${latest_openssl_published}" "${target_openssl}"
  report_held_release duo_unix "${latest_duo}" "${latest_duo_published}" \
    "${target_duo}"

  return 0
}

# Says how the helper ended, using its documented exit statuses.
#
# - It takes the helper's status, and the log holding its output.
#
# - docs/references/exit-codes.md says what each status means.
report_helper_failure() {
  if ((${#} != 2)); then
    fail "report_helper_failure needs a status and a log"

    return 1
  fi

  local helper_status="${1}" log_file="${2}"

  case "${helper_status}" in
    2)
      fail "the install was refused, so the new module wasn't installed;" \
        "see ${log_file}"
      ;;
    3)
      fail "no Duo approval arrived, so the old module was restored"
      ;;
    4)
      fail "the install was interrupted, so the old module was restored"
      ;;
    5)
      fail "RESTORE FAILED: test sudo now, and see the playbook;" \
        "log: ${log_file}"
      ;;
    *)
      fail "the helper ended with status ${helper_status}: test sudo;" \
        "${log_file}"
      ;;
  esac

  # Show the helper's own words, so nobody has to go looking for them.
  tail -n "${SHOWN_INSTALL_LOG_LINES}" "${log_file}" >&2

  return "$?"
}
