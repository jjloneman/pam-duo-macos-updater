#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the script and the root-owned helper agree: the arguments, the markers
# each waits for, the exit statuses and the log.
#
# - It runs the real install code against a sandbox copy of the real helper,
#   with only sudo played.
#
# - test/install.test.zsh covers the script's side alone, and the root-helper
#   tests cover the helper's.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/root_helper_helpers.zsh"
source "${0:A:h}/tool_helpers.zsh"
source "${REPO_ROOT}/lib/downloads.zsh"
source "${REPO_ROOT}/lib/install.zsh"
source "${REPO_ROOT}/lib/logging.zsh"
source "${REPO_ROOT}/lib/reports.zsh"
source "${REPO_ROOT}/lib/touch_id.zsh"

# Installs the new module, then checks how that ended and what it left.
#
# - It takes the status, then what expect_files does.
expect_install() {
  if ((${#} != 4)); then
    print -r -- "expect_install needs a status and three files' text" >&2

    return 2
  fi

  call install_module "${SANDBOX}/new.so" "${SANDBOX}/build.log"
  expect_equal "status" "${1}" "${CALL_STATUS}"
  expect_files "${@[2,-1]}"
  expect_clean_run "$(< "${SANDBOX}/build.log")${CALL_OUTPUT}"

  return 0
}

# Sets up an install whose helper waits until sudo answers the second approval.
prepare_handoff() {
  prepare_install
  set_faults "sleep every hold"
  : > "${SANDBOX}/build.log"
  typeset -ga FAILING=()
  typeset -g HELPER_PATH="${SANDBOX}/libexec/pam-duo-macos-updater-root"
  typeset -gi SWAP_WAIT_SECONDS=300

  return 0
}

# Waits a tenth of a second for each second asked, so the wait for the swap is
# short but still bounded.
sleep() {
  command sleep 0.1

  return "$?"
}

# Plays sudo, running what it's given as this user, unless a test refuses it.
#
# - `exec` keeps the helper's process ID the one the script waits for.
sudo() {
  case "${1}" in
    -A)
      if ! succeeds proof; then
        : > "${SANDBOX}/denied"

        return 1
      fi

      "${@[2,-1]}"
      ;;
    -k | -v)
      return 0
      ;;
    -n)
      exec "${@[2,-1]}"
      ;;
    *)
      print -r -- "unexpected: sudo $*"

      return 97
      ;;
  esac

  return "$?"
}

# Tests an approval that arrives, and one that's refused.
test_approvals() {
  describe "install_module, with the real helper"
  test_case "keeps the new module once it's approved"

  # Given - both approvals
  prepare_handoff

  # When/Then - the new module stays
  expect_install 0 new old none
  expect_no_leftovers
  expect_contains "log" "proven after" "$(< "${SANDBOX}/build.log")"

  test_case "says the old module is back when the second is refused"

  # Given - a second approval that's refused
  prepare_handoff
  typeset -ga FAILING=(proof)

  # When/Then - the old one is back
  expect_install 1 old old none
  expect_no_leftovers
  expect_equal "reason" \
    "no Duo approval arrived, so the old module was restored" "${last_error}"

  return 0
}

# Tests an install the helper refuses.
test_refusal() {
  describe "install_module, when the real helper refuses"
  test_case "says why, and never asks for the second approval"

  # Given - a config that would fail open
  prepare_handoff
  print -r -- "failmode = safe" > "${SANDBOX}/pam_duo.conf"

  # When/Then - nothing changes, and the helper's reason is shown
  expect_install 1 old none none
  expect_contains "reason" "so the new module wasn't installed" "${last_error}"
  expect_contains "helper's reason" "must set failmode = secure" \
    "${CALL_OUTPUT}"
  expect_missing "second approval" "second push" "${CALL_OUTPUT}"

  return 0
}

# Tests an install that follows one that never finished.
test_unfinished_install() {
  describe "install_module, after an install that never finished"
  test_case "isn't fooled by the marker that one left"

  # Given - an unproven module live, with another run's marker
  prepare_handoff
  leave_unfinished_install

  # When/Then - the new module is in, and the proven one is kept
  expect_install 0 new old none
  expect_contains "log" "didn't finish; restoring first" \
    "$(< "${SANDBOX}/build.log")"

  test_case "shows that it restored the old module, when it then refuses"

  # Given - the same, with a config that would fail open
  prepare_handoff
  leave_unfinished_install
  print -r -- "failmode = safe" > "${SANDBOX}/pam_duo.conf"

  # When/Then - the proven module is back, and nothing claims otherwise
  expect_install 1 old old none
  expect_contains "restore" "restored the previous module" "${CALL_OUTPUT}"
  expect_contains "helper's reason" "must set failmode = secure" \
    "${CALL_OUTPUT}"
  expect_missing "claim" "nothing changed" "${CALL_OUTPUT}"

  test_case "never says it restored when it couldn't"

  # Given - the same marker, with no proven module to go back to
  prepare_handoff
  print -r -- "run.0" > "${SWAPPED_FLAG}"

  # When/Then - it says so, and the marker stays for the daily check
  expect_install 1 old none run.0
  expect_contains "reason" "RESTORE FAILED" "${last_error}"
  expect_missing "claim" "was restored" "${CALL_OUTPUT}"

  return 0
}

run_module_tests "helper handoff" \
  test_approvals \
  test_refusal \
  test_unfinished_install
exit "$?"
