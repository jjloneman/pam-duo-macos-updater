#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the root-owned helper restores an install that never finished before
# anything can refuse, so an unrelated problem never keeps an unproven module
# live.
#
# - test/root-helper-proof.test.zsh covers what follows when nothing refuses.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"

# Checks that a run put the proven module back, and was then refused.
#
# - It takes part of the reason.
expect_restored_then_refused() {
  if ((${#} != 1)); then
    print -r -- "expect_restored_then_refused needs part of the reason" >&2

    return 2
  fi

  expect_outcome 2 old old none
  expect_no_leftovers
  expect_contains "restore" "restored the previous module" "${HELPER_OUTPUT}"
  expect_contains "reason" "${1}" "${HELPER_OUTPUT}"

  return 0
}

# Tests what stops the new install once the earlier one is restored.
#
# - The restore makes the first call to cp, mv and sync, so each fault is at a
#   later one.
test_failed_install() {
  local install_fault

  describe "pam-duo-macos-updater-root, failing after an unfinished install"
  test_case "leaves the proven module live and no staged copy"

  for install_fault in "cp 2" "install 1" "mv 2" "sync 2" "sync 3"; do
    # Given - an unproven module live, and that call failing
    prepare_install
    leave_unfinished_install
    set_faults "${install_fault} fail"

    # When/Then - the proven module is back
    install_new_module
    expect_restored_then_refused "${install_fault% *}: failing"
  done

  # Given - a module that changed since it was verified
  prepare_install
  leave_unfinished_install

  # When/Then - the same
  run_helper "${SANDBOX}/new.so" "${(l:64::0:):-}" run.1
  expect_restored_then_refused "changed since it was verified"

  return 0
}

# Tests that a run that can't take the lock leaves another's install alone.
test_lock() {
  describe "pam-duo-macos-updater-root, without its lock"
  test_case "restores nothing"

  # Given - an unproven module live, and a lock it can't make
  prepare_install
  leave_unfinished_install
  set_faults "touch 1 fail"

  # When/Then - it's refused, with the marker kept
  install_new_module
  expect_outcome 2 unproven old run.0
  expect_missing "restore" "restoring first" "${HELPER_OUTPUT}"

  return 0
}

# Tests an unfinished install whose module has since been removed.
test_missing_module() {
  describe "pam-duo-macos-updater-root, with a marker and no module"
  test_case "restores the proven module, then installs"

  # Given - no module, and an approval for the new one
  prepare_install
  leave_unfinished_install
  rm -f -- "${PAM_MODULE_PATH}"
  set_faults "sleep 1 touch ${CONFIRMED_FLAG}"

  # When/Then - the new module is in, and the proven one is kept
  install_new_module
  expect_outcome 0 new old none
  expect_no_leftovers

  return 0
}

# Tests a setup the helper refuses before it stages anything.
test_unsafe_setup() {
  describe "pam-duo-macos-updater-root, refusing after an unfinished install"
  test_case "restores first when Duo's config would fail open"

  # Given - an unproven module live, and a second failmode line
  prepare_install
  leave_unfinished_install
  print -r -- "failmode = safe" >> "${SANDBOX}/pam_duo.conf"

  # When/Then - the proven module is back
  install_new_module
  expect_restored_then_refused "must set failmode exactly once"

  test_case "restores first when OpenSSL's folder is open to others"

  # Given - the same, with a looser mode
  prepare_install
  leave_unfinished_install
  chmod 775 "${SANDBOX}/ssl"

  # When/Then - the proven module is back
  install_new_module
  expect_restored_then_refused "must be owned by root, mode 755"

  test_case "restores first when Duo isn't turned on"

  # Given - the same, with no line that turns it on
  prepare_install
  leave_unfinished_install
  : > "${SANDBOX}/sudo_local"

  # When/Then - the proven module is back
  install_new_module
  expect_restored_then_refused "Duo isn't turned on"

  return 0
}

run_module_tests "root helper leftovers" \
  test_failed_install \
  test_lock \
  test_missing_module \
  test_unsafe_setup
exit "$?"
