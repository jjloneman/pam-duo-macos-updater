# Decides whether there's anything to build, then builds it, and installs it
# when asked to.
#
# - Everything here must run in the main shell, as the release state, the build
#   folder and the lock are all lost in `$( )`.

# Builds and verifies the targets without installing them.
#
# - It takes whether to build even when up to date, as `true` or `false`.
build_only() {
  if ((${#} != 1)); then
    fail "build_only needs to know whether to build when up to date"

    return 1
  fi

  local log_file

  if ! preflight; then
    return 1
  fi

  if ! wait_for_turn; then
    return 1
  fi

  if ! is_build_needed "${1}"; then
    report_finished_elsewhere

    return "$?"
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
  if ! is_build_needed "${reinstall}"; then
    print -r -- "Already up to date: OpenSSL ${installed_openssl}," \
      "duo_unix ${installed_duo}. Use --reinstall to rebuild anyway."

    return 0
  fi

  if [[ ${subcommand} == rebuild ]]; then
    rebuild_now "${reinstall}"
  else
    build_only "${reinstall}"
  fi

  return "$?"
}

# Succeeds if there's an update to build, or a build was asked for anyway.
#
# - It takes whether to build even when up to date, as `true` or `false`.
is_build_needed() {
  if ((${#} != 1)); then
    fail "is_build_needed needs to know whether to build when up to date"

    return 1
  fi

  if [[ ${1} == true ]]; then
    return 0
  fi

  is_update_ready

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
# - It takes whether to build even when up to date, as `true` or `false`.
rebuild_now() {
  if ((${#} != 1)); then
    fail "rebuild_now needs to know whether to build when up to date"

    return 1
  fi

  local log_file

  if ! is_install_possible; then
    return 1
  fi

  if ! wait_for_turn; then
    return 1
  fi

  if ! is_build_needed "${1}"; then
    report_finished_elsewhere

    return "$?"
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

# Says that another run installed the update while this one waited.
#
# - It fails if that run never finished its install, as the module in place
#   then hasn't been proven. The marker alone says so, as this run now holds the
#   lock.
report_finished_elsewhere() {
  local installed_text="OpenSSL ${installed_openssl}, duo_unix ${installed_duo}"

  if [[ -e ${SWAPPED_FLAG} ]]; then
    fail "another run installed ${installed_text}, but didn't finish: run" \
      "pam-duo-macos-updater status, then test sudo"

    return 1
  fi

  print -r -- "Nothing left to do: another run installed ${installed_text}."

  return 0
}

# Rebuilds if a release is ready, called by `update`.
#
# - Returns 1 on any failure, so `update` can say so while carrying on.
#
# - That includes a problem left from earlier, which doesn't stop an install.
#   It still returns 1 when that install fixes the problem, since it warned.
update_if_ready() {
  local -i failed=0

  # `update` may run on a Mac that doesn't use Duo, which isn't a problem.
  if ! is_duo_expected; then
    return 0
  fi

  if ! report_local_problems; then
    failed=1
  fi

  # With no module, which was just reported, there's nothing to compare.
  if [[ ! -e ${PAM_MODULE_PATH} ]]; then
    return 1
  fi

  if ! load_targets false; then
    return 1
  fi

  if ! warn_if_release_removed; then
    failed=1
  fi

  if ! is_update_ready; then
    print -r -- "Duo module is up to date: OpenSSL ${installed_openssl}," \
      "duo_unix ${installed_duo}"

    return "${failed}"
  fi

  if ! rebuild_now false; then
    return 1
  fi

  return "${failed}"
}

# Takes the lock, so two runs can't build or swap at the same time, then chooses
# the targets again.
#
# - It may have waited for another run, so it reads what's installed again. It
#   doesn't look up the releases again, as that wait is only minutes.
wait_for_turn() {
  if ! take_lock "${UPDATE_LOCK_WAIT_SECONDS}"; then
    return 1
  fi

  if ! load_installed_versions; then
    return 1
  fi

  choose_targets

  return "$?"
}
