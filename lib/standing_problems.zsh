# Reports what stays wrong, or soon will be, until a person acts.
#
# - `auto` and `status` both use these checks, so they can't disagree about one.
#   docs/decisions/standing-problems.md has the rules.
#
# - Each looks at the problem itself, never at its alert's marker, which can
#   outlive a fix, and is missing when the alert couldn't be sent.
#
# - A problem goes to stderr, and a fact to stdout.

# Succeeds if another run holds this user's lock.
#
# - It asks in a subshell, whose lock ends with it. The lock is a shared one, so
#   a run that starts in that moment may say it's waiting, then get its turn
#   about a second later.
#
# - zsystem returns 2 only for a lock that's held, once the time is up. Anything
#   else, such as a file it can't open, mustn't hide an unfinished install.
is_another_run_active() {
  local -i lock_status

  (zsystem flock -r -t "${LOCK_TEST_SECONDS}" "${BUILD_LOCK_FILE}") 2> /dev/null
  lock_status="$?"

  return "$((lock_status != 2))"
}

# Succeeds if this Mac should have the module.
#
# - `update` may run on a Mac that doesn't use Duo, so a missing module counts
#   only where the daily job was set up or an install never finished.
is_duo_expected() {
  if [[ -e ${PAM_MODULE_PATH} || -e ${AGENT_PLIST} ||
    -e ${SWAPPED_FLAG} ]]; then
    return 0
  fi

  return 1
}

# Reports each problem this Mac can find alone, returning 1 if any counts.
#
# - It runs before any lookup, so being offline hides none of them.
report_local_problems() {
  local problem_check
  local -i failed=0

  for problem_check in warn_if_module_missing warn_if_install_unfinished \
    is_helper_current warn_if_unmonitored warn_if_series_ending; do
    if ! "${problem_check}"; then
      failed=1
    fi
  done

  return "${failed}"
}

# Warns if an install never finished, returning 1 if so.
#
# - Its marker is there during an install too, so the lock tells them apart.
warn_if_install_unfinished() {
  if [[ ! -e ${SWAPPED_FLAG} ]]; then
    return 0
  fi

  if is_another_run_active; then
    print -r -- "Another run is still working, so it's too soon to say" \
      "whether its install finished."

    return 0
  fi

  # A run that has just ended removed its marker before it let go of the lock.
  if [[ ! -e ${SWAPPED_FLAG} ]]; then
    return 0
  fi

  print -r -u2 -- "WARNING: an install didn't finish, so test sudo now"

  return 1
}

# Warns if the module is missing, returning 1 if so.
warn_if_module_missing() {
  if [[ -e ${PAM_MODULE_PATH} ]]; then
    return 0
  fi

  print -r -u2 -- "WARNING: ${PAM_MODULE_PATH} is missing, so Duo can't be" \
    "approving sudo"

  return 1
}

# Warns if an installed release is no longer listed, returning 1 if so.
#
# - It needs load_release_state to have run.
warn_if_release_removed() {
  local -a removed_releases

  if are_releases_listed; then
    return 0
  fi

  if [[ ${openssl_listed} != true ]]; then
    removed_releases+=("OpenSSL ${installed_openssl}")
  fi

  if [[ ${duo_listed} != true ]]; then
    removed_releases+=("duo_unix ${installed_duo}")
  fi

  print -r -u2 -- "WARNING: a release in use is no longer listed, so it may" \
    "have been pulled: ${(j:, :)removed_releases}"

  return 1
}
