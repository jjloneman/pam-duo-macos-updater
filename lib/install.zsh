# Installs a verified module through the root-owned helper, then proves sudo
# works with it.
#
# - The helper swaps the module, then waits until sudo succeeds or it times out,
#   and restores the old module if it doesn't.

# Asks for the approval that starts an install.
approve_install() {
  # Forget any recent approval, so starting an install always takes a new one.
  sudo -k

  # Authenticate up front, so the helper can start without a prompt.
  print -r -- "Approve this Duo push to install the new module:"

  if ! sudo -v; then
    fail "sudo authentication failed, so nothing was installed"

    return 1
  fi

  return 0
}

# Installs a verified module with root, then proves sudo works with it.
#
# - It takes the module and the build's log.
install_module() {
  if ((${#} != 2)); then
    fail "install_module needs a module and a log"

    return 1
  fi

  local module="${1}" log_file="${2}" checksum

  # Record its checksum, so root can refuse anything changed since verifying.
  if ! checksum="$(sha256_of "${module}")"; then
    return 1
  fi

  # Look again, as sudo's config may have changed during the build.
  if ! is_touch_id_kept_out; then
    return 1
  fi

  if ! approve_install; then
    return 1
  fi

  if ! swap_and_prove "${module}" "${checksum}" "${log_file}"; then
    return 1
  fi

  is_module_installed "${checksum}"

  return "$?"
}

# Succeeds if the module in place is the one that was verified.
is_module_installed() {
  if ((${#} != 1)); then
    fail "is_module_installed needs a checksum"

    return 1
  fi

  local installed_checksum

  if ! installed_checksum="$(sha256_of "${PAM_MODULE_PATH}")"; then
    return 1
  fi

  if [[ ${installed_checksum} != "${1}" ]]; then
    fail "${PAM_MODULE_PATH} isn't the module just verified: test sudo now"

    return 1
  fi

  return 0
}

# Succeeds if the helper has marked the swap for this particular run.
#
# - A marker from another run holds a different ID, and the helper writes
#   `pending` before the swap, so the marker existing isn't enough.
#
# - An unreadable marker counts as not done.
is_swap_done() {
  if ((${#} != 1)); then
    fail "is_swap_done needs a run's ID"

    return 1
  fi

  if [[ -r ${SWAPPED_FLAG} && $(< "${SWAPPED_FLAG}") == "${1}" ]]; then
    return 0
  fi

  return 1
}

# Asks for the approval that proves the new module, which the helper waits for.
#
# - SUDO_ASKPASS is /usr/bin/false and sudo gets -A, so the password can't stand
#   in for Duo: only a real approval passes.
#
# - -A is also what makes Apple's Touch ID module decline, as
#   is_touch_id_kept_out says, so it can't be swapped for another way of
#   refusing the password.
prove_module() {
  # Forget the earlier approval, so the next sudo has to use the new module.
  sudo -k

  print -r -- "Approve this second push to prove the new module works:"

  if ! SUDO_ASKPASS=/usr/bin/false sudo -A /usr/bin/touch \
    "${CONFIRMED_FLAG}"; then
    print -r -u2 -- "pam-duo-macos-updater: approval failed;" \
      "waiting for the rollback"
  fi

  return 0
}

# Has the helper swap the module as root, and asks for the proof it waits for.
#
# - It takes the module, its checksum and the build's log, and returns 1 unless
#   the helper says the new module was proven.
#
# - The helper is this function's own job, so it has to be started, and waited
#   for, here: `wait` in another shell, such as `$( )`, can't see it.
swap_and_prove() {
  if ((${#} != 3)); then
    fail "swap_and_prove needs a module, a checksum and a log"

    return 1
  fi

  local module="${1}" checksum="${2}" log_file="${3}" helper_pid run_id
  local -i helper_status is_swapped=0

  # Name this run, so a marker left by an earlier one can't be mistaken for it.
  run_id="${$}.$(date +%s)"

  # Start the helper in the background, while the approval is fresh.
  sudo -n "${HELPER_PATH}" "${module}" "${checksum}" "${run_id}" \
    >> "${log_file}" 2>&1 &
  helper_pid="${!}"

  if wait_for_swap "${run_id}" "${helper_pid}"; then
    is_swapped=1
    prove_module
  fi

  # Wait for the helper's verdict, in case it's only slow. Without the swap
  # nothing was proven, so that's a failure however the helper ended.
  wait "${helper_pid}"
  helper_status="$?"

  if ((is_swapped == 0 || helper_status != 0)); then
    report_helper_failure "${helper_status}" "${log_file}"

    return 1
  fi

  return 0
}

# Waits for the helper to swap the module, and succeeds once it has.
#
# - It takes the run's ID and the helper's process ID, and stops early if the
#   helper ends.
wait_for_swap() {
  if ((${#} != 2)); then
    fail "wait_for_swap needs a run's ID and a process ID"

    return 1
  fi

  local run_id="${1}" helper_pid="${2}"
  local -i waited=0

  while ((waited < SWAP_WAIT_SECONDS)); do
    if is_swap_done "${run_id}"; then
      return 0
    fi

    # The helper runs as root, so this uses ps, as kill -0 would be refused.
    if ! ps -p "${helper_pid}" > /dev/null; then
      break
    fi

    sleep 1
    waited=$((waited + 1))
  done

  # Look again, as the swap may have landed since the loop last looked.
  is_swap_done "${run_id}"

  return "$?"
}
