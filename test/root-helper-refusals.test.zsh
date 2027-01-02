#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the root-owned helper refuses anything unsafe, says why, and changes
# nothing live when it does.
#
# - test/helper-config.test.zsh covers each Duo config it refuses,
#   test/root-helper-arguments.test.zsh its arguments, and
#   test/root-helper-leftover.test.zsh a refusal after an unfinished install.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# Checks that a run was refused with nothing live changed, and said why.
#
# - It takes part of the reason.
expect_refused() {
  if ((${#} != 1)); then
    print -r -- "expect_refused needs part of the reason" >&2

    return 2
  fi

  expect_outcome 2 old none none
  expect_no_leftovers
  expect_contains "reason" "${1}" "${HELPER_OUTPUT}"

  return 0
}

# Tests the Duo config's owner, mode and settings.
test_duo_config() {
  local stat_fault

  describe "pam-duo-macos-updater-root, checking Duo's config"
  test_case "refuses one others can read"

  # Given - one with a looser mode
  prepare_install
  chmod 644 "${SANDBOX}/pam_duo.conf"

  # When/Then - it's refused
  install_new_module
  expect_refused "${SANDBOX}/pam_duo.conf must be root:wheel mode 600"

  test_case "refuses one root doesn't own, or whose owner it can't tell"

  for stat_fault in "print nobody:wheel:600" "print root:staff:600" fail; do
    # Given - that answer from stat
    prepare_install
    set_faults "stat 1 ${stat_fault}"

    # When/Then - it's refused
    install_new_module
    expect_refused "must be root:wheel mode 600"
  done

  test_case "refuses one that would fail open"

  # Given - a second failmode line
  prepare_install
  print -r -- "failmode = safe" >> "${SANDBOX}/pam_duo.conf"

  # When/Then - it's refused
  install_new_module
  expect_refused "must set failmode exactly once"

  return 0
}

# Tests a flush to disk that fails, before the marker or after it.
test_flush_failures() {
  local -i flush_call

  describe "pam-duo-macos-updater-root, when it can't flush to disk"
  test_case "leaves the old module live and no marker"

  for flush_call in 1 2; do
    # Given - the flush before the marker failing, then the one after it
    prepare_install
    set_faults "sync ${flush_call} fail"

    # When/Then - it stops there, and removes the staged copy
    install_new_module
    expect_outcome 2 old old none
    expect_no_leftovers
    expect_contains "reason for flush ${flush_call}" "sync: failing" \
      "${HELPER_OUTPUT}"
  done

  return 0
}

# Tests that one run at a time does anything.
test_lock() {
  describe "pam-duo-macos-updater-root, taking its lock"
  test_case "refuses when it can't make its lock"

  # Given - a touch that fails
  prepare_install
  set_faults "touch 1 fail"

  # When/Then - it's refused
  install_new_module
  expect_refused "touch: failing"

  test_case "refuses a second install while the first waits for its proof"

  # Given - one that starts another as it waits, and is then approved
  prepare_install
  set_faults "sleep 1 rerun" "sleep 2 touch ${CONFIRMED_FLAG}"

  # When - running it
  install_new_module

  # Then - the second is refused, and the first is proven all the same
  expect_equal "second status" "2" "$(< "${SANDBOX}/second-status")"
  expect_equal "second output" \
    "another install is still waiting; try again in 3 minutes" \
    "$(< "${SANDBOX}/second-output")"
  expect_outcome 0 new old none

  return 0
}

# Tests an install with no module in place yet.
test_missing_module() {
  describe "pam-duo-macos-updater-root, with no module"
  test_case "refuses when there's no module to restore"

  # Given - none
  prepare_install
  rm -f -- "${PAM_MODULE_PATH}"

  # When/Then - it's refused
  install_new_module
  expect_outcome 2 none none none
  expect_contains "reason" "${PAM_MODULE_PATH} is missing" "${HELPER_OUTPUT}"

  return 0
}

# Tests who may run it.
test_root() {
  local root_check='  if ((EUID != 0)); then'

  describe "pam-duo-macos-updater-root, before anything else"
  test_case "refuses to run as anyone but root"

  # Given - a copy that still checks
  prepare_install
  make_helper_copy "${SANDBOX}/libexec" "${root_check}" "${root_check}"

  # When/Then - this user is refused, before any lock is made
  install_new_module
  expect_refused "not running as root"
  expect_equal "lock" "none" "$(read_or_none "${LOCK_FILE}")"

  return 0
}

# Tests what stops an install before the swap.
test_staging() {
  describe "pam-duo-macos-updater-root, staging the module"
  test_case "refuses a module that changed since it was verified"

  # Given - an install that would work
  prepare_install

  # When/Then - another module's checksum is refused
  run_helper "${SANDBOX}/new.so" "${(l:64::0:):-}" run.1
  expect_refused "${SANDBOX}/new.so changed since it was verified"

  # Given - a shasum that fails
  prepare_install
  set_faults "shasum 1 fail"

  # When/Then - it's refused too
  install_new_module
  expect_refused "changed since it was verified"

  test_case "changes nothing live when it can't copy either module"

  # Given - an install that fails
  prepare_install
  set_faults "install 1 fail"

  # When/Then - it's refused
  install_new_module
  expect_refused "install: failing"

  # Given - a copy of the old module that fails
  prepare_install
  set_faults "cp 1 fail"

  # When/Then - it's refused
  install_new_module
  expect_refused "cp: failing"

  return 0
}

# Tests OpenSSL's folder, and the line that turns Duo on.
test_sudo_files() {
  describe "pam-duo-macos-updater-root, checking what sudo reads"
  test_case "refuses an OpenSSL folder others can write to"

  # Given - one with a looser mode
  prepare_install
  chmod 775 "${SANDBOX}/ssl"

  # When/Then - it's refused
  install_new_module
  expect_refused "${SANDBOX}/ssl must be owned by root, mode 755"

  # Given - one another user owns
  prepare_install
  set_faults "stat 2 print nobody:755"

  # When/Then - it's refused
  install_new_module
  expect_refused "${SANDBOX}/ssl must be owned by root, mode 755"

  test_case "refuses when no live line turns Duo on"

  # Given - a line that's commented out
  prepare_install
  print -r -- "  # auth sufficient ${PAM_MODULE_PATH}" > "${SANDBOX}/sudo_local"

  # When/Then - it's refused
  install_new_module
  expect_refused "Duo isn't turned on in ${SANDBOX}/sudo_local"

  # Given - no file at all
  prepare_install
  rm -f -- "${SANDBOX}/sudo_local"

  # When/Then - it's refused
  install_new_module
  expect_refused "Duo isn't turned on in ${SANDBOX}/sudo_local"

  return 0
}

# Tests a marker or a rename that fails.
test_swap_failures() {
  describe "pam-duo-macos-updater-root, when it can't swap"
  test_case "changes nothing live when it can't write its marker"

  # Given - a marker it can't write to
  prepare_install
  set_faults "cp 1 lock ${SWAPPED_FLAG}"

  # When/Then - it stops there, and removes the staged copy
  install_new_module
  expect_outcome 2 old old none
  expect_no_leftovers
  expect_contains "reason" "permission denied" "${HELPER_OUTPUT}"

  test_case "clears its marker when it can't move the module"

  # Given - a rename that fails
  prepare_install
  set_faults "mv 1 fail"

  # When/Then - it stops there, and removes the staged copy
  install_new_module
  expect_outcome 2 old old none
  expect_no_leftovers
  expect_contains "reason" "couldn't swap in the new module" \
    "${HELPER_OUTPUT}"

  return 0
}

run_module_tests "root helper refusals" \
  test_duo_config \
  test_flush_failures \
  test_lock \
  test_missing_module \
  test_root \
  test_staging \
  test_sudo_files \
  test_swap_failures
exit "$?"
