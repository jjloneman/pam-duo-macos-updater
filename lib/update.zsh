# Decides whether there's anything to build, then builds it, and installs it
# when asked to.
#
# - Everything here must run in the main shell, as the release state, the build
#   folder and the lock are all lost in `$( )`.

# Builds and verifies the targets without installing them.
#
# - It takes a lock, so two runs can't build at the same time.
build_only() {
  local log_file

  if ! preflight; then
    return 1
  fi

  if ! take_lock; then
    return 1
  fi

  log_file="$(name_build_log)"
  print -r -- "$(describe_targets). Build log: ${log_file}"

  if ! build_module "${log_file}"; then
    return 1
  fi

  print -r -- "Built and verified. Nothing was installed."

  return 0
}

# Builds a module, and installs it for `rebuild`.
#
# - It takes the subcommand, then whether to ignore the moratorium, and whether
#   to build even when up to date, each `true` or `false`.
build_or_rebuild() {
  if ((${#} != 3)); then
    fail "build_or_rebuild needs a subcommand and two options"

    return 1
  fi

  local subcommand="${1}" ignore_moratorium="${2}" reinstall="${3}"

  # Reading the current state needs the module, which must already exist.
  if [[ ! -e ${PAM_MODULE_PATH} ]]; then
    fail "${PAM_MODULE_PATH} isn't installed yet; follow the playbook first"

    return 1
  fi

  if ! load_targets "${ignore_moratorium}"; then
    return 1
  fi

  # Stop if there's nothing to do, unless a rebuild was asked for anyway.
  if [[ ${reinstall} != true ]]; then
    if ! is_update_ready; then
      print -r -- "Already up to date: OpenSSL ${installed_openssl}," \
        "duo_unix ${installed_duo}. Use --reinstall to rebuild anyway."

      return 0
    fi
  fi

  if [[ ${subcommand} == rebuild ]]; then
    rebuild_now
  else
    build_only
  fi

  return "$?"
}

# Succeeds if an install could start, and then be proven.
#
# - Each check says why it failed, and none of them changes anything.
is_install_possible() {
  # Installing takes approvals, which need someone at a terminal.
  if ! is_terminal_attached; then
    fail "installing needs a terminal, for the Duo approvals"

    return 1
  fi

  if ! preflight; then
    return 1
  fi

  # Without a safe helper, there's no point building anything.
  if ! is_helper_current; then
    return 1
  fi

  # Nor is there if something other than Duo could pass the proof.
  is_touch_id_kept_out

  return "$?"
}

# Finds out what's installed and available, and chooses the targets.
#
# - It takes whether to ignore the moratorium, as `true` or `false`.
load_targets() {
  if ((${#} != 1)); then
    fail "load_targets needs to know whether to ignore the moratorium"

    return 1
  fi

  local cutoff

  # When asked to skip the moratorium, every release so far counts as old.
  if [[ ${1} == true ]]; then
    print -r -- "Ignoring the ${MORATORIUM_DAYS}-day moratorium, as requested."
    cutoff="$(date +%s)"
  else
    cutoff="$(moratorium_cutoff)"
  fi

  if ! load_release_state "${cutoff}"; then
    return 1
  fi

  if ! choose_targets; then
    return 1
  fi

  report_held_releases

  return 0
}

# Builds, verifies, installs, and proves a new module right now.
#
# - It takes a lock, so two runs can't build or swap at the same time.
rebuild_now() {
  local log_file

  if ! is_install_possible; then
    return 1
  fi

  if ! take_lock; then
    return 1
  fi

  log_file="$(name_build_log)"
  print -r -- "$(describe_targets). Build log: ${log_file}"

  if ! build_module "${log_file}"; then
    return 1
  fi

  if ! install_module "${build_dir}/pam_duo.so" "${log_file}"; then
    return 1
  fi

  # The alerts about this update are over.
  rm -f -- "${STATE_DIR}"/alerted-update-ready-*(N)
  log "installed OpenSSL ${target_openssl} and duo_unix ${target_duo}"

  return "$?"
}

# Rebuilds if a release is ready, called by `update`.
#
# - A Mac with no module isn't using Duo, which isn't a problem: `update` may
#   run on Macs that don't.
#
# - Returns 1 on any failure, so `update` can say so while carrying on.
#
# - Of the problems left from earlier, it reports only a daily job that has
#   stopped succeeding, and OpenSSL's series ending, which doesn't fail it. It
#   checks the helper too, but only when there's a release to install.
update_if_ready() {
  local -i failed=0

  if [[ ! -e ${PAM_MODULE_PATH} ]]; then
    return 0
  fi

  # Warn if the daily job isn't watching, as alerts then won't arrive.
  if ! warn_if_unmonitored; then
    failed=1
  fi

  if ! load_targets false; then
    return 1
  fi

  warn_if_series_ending

  if ! is_update_ready; then
    print -r -- "Duo module is up to date: OpenSSL ${installed_openssl}," \
      "duo_unix ${installed_duo}"

    return "${failed}"
  fi

  if ! rebuild_now; then
    return 1
  fi

  return "${failed}"
}
