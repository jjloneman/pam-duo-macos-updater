#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves an install takes two approvals in order, and passes only when the
# helper swapped the module for this run and said it was proven.
#
# - The stand-in sudo plays the helper too, in the background, as the real one
#   runs. test/helper-handoff.test.zsh runs the real one.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# How the stand-in helper ends.
typeset -gi HELPER_STATUS=0

# What the stand-in helper writes as the run it swapped for: `run` for this
# one's ID, nothing for no swap, or any other text for another run's.
typeset -g SWAP_MARKER="run"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/install.zsh"
source "${LIB_DIR}/logging.zsh"

# Order: it stands in for what the module calls, so it follows it.
source "${0:A:h}/install_helpers.zsh"

# Tests an install that works.
test_install() {
  describe "install_module"
  test_case "takes an approval, swaps, then takes a second to prove it"

  # Given - an old module, a new one, and time for the helper to start
  write_modules

  # When - installing the new one
  call install_module "${SANDBOX}/new.so" "${SANDBOX}/build.log"

  # Then - each step ran in order, and no password could stand in for Duo
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "Approve this Duo push to install the new module:
Approve this second push to prove the new module works:" "${CALL_OUTPUT}"
  expect_equal "calls" "sudo -k
sudo -v
sudo -n ${HELPER_PATH} ${SANDBOX}/new.so sum of new
sudo -k
sudo -A /usr/bin/touch ${CONFIRMED_FLAG} with /usr/bin/false" \
    "$(read_calls | grep -v '^sleep')"
  expect_equal "log" "helper output" "$(< "${SANDBOX}/build.log")"
  expect_equal "module" "new" "$(< "${PAM_MODULE_PATH}")"

  return 0
}

# Tests what fails an install before the helper starts.
test_refusals() {
  local failing_step step_function

  describe "install_module, before the swap"
  test_case "installs nothing without the first approval"

  # Given - an approval that's refused
  write_modules
  typeset -ga FAILING=(approval)

  # When/Then - the helper never starts
  call install_module "${SANDBOX}/new.so" "${SANDBOX}/build.log"
  expect_equal "approval" "1" "${CALL_STATUS}"
  expect_equal "reason" "sudo authentication failed, so nothing was installed" \
    "${last_error}"
  expect_equal "calls" $'sudo -k\nsudo -v' "$(read_calls)"

  test_case "asks for nothing without a checksum, or if Touch ID could pass"

  for failing_step in new.so touch-id; do
    # When/Then - it stops before the first approval
    typeset -ga FAILING=("${failing_step}")
    rm -f -- "${SANDBOX}/calls"
    call install_module "${SANDBOX}/new.so" "${SANDBOX}/build.log"
    expect_equal "${failing_step}" "1" "${CALL_STATUS}"
    expect_equal "${failing_step}'s calls" "" "$(read_calls)"
  done

  test_case "refuses to run without its arguments"

  # When/Then - calling each function with none
  typeset -ga FAILING=()

  for step_function in install_module is_module_installed is_swap_done \
    swap_and_prove wait_for_swap; do
    expect_needs_arguments "${step_function}"
  done

  return 0
}

# Tests a second approval that fails.
test_refused_proof() {
  describe "install_module, when the proof is refused"
  test_case "waits for the helper's verdict when the approval fails"

  # Given - a swap, a refused second push, and a helper that restores
  typeset -gi HELPER_STATUS=3
  typeset -ga FAILING=(proof)
  write_modules

  # When - installing
  call install_module "${SANDBOX}/new.so" "${SANDBOX}/build.log"
  typeset -gi HELPER_STATUS=0

  # Then - it says so, and reports how the helper ended
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "output" "approval failed; waiting for the rollback
helper failed: 3, ${SANDBOX}/build.log" "${CALL_OUTPUT}"

  return 0
}

# Tests a helper that doesn't swap, or doesn't prove the module.
test_unproven() {
  local swap_marker

  describe "install_module, when the module isn't proven"
  test_case "fails with no second push when the helper never swaps"

  for swap_marker in "" pending "another run"; do
    # Given - a helper that ends well, having marked no swap for this run
    typeset -g SWAP_MARKER="${swap_marker}"
    write_modules

    # When - installing
    call install_module "${SANDBOX}/new.so" "${SANDBOX}/build.log"

    # Then - it's a failure all the same
    expect_equal "status, marked '${swap_marker}'" "1" "${CALL_STATUS}"
    expect_contains "report" "helper failed: 0, ${SANDBOX}/build.log" \
      "${CALL_OUTPUT}"
    expect_missing "proof" "sudo -A" "$(read_calls)"
  done

  typeset -g SWAP_MARKER="run"

  return 0
}

# Tests the wait's limit.
test_wait() {
  describe "wait_for_swap"
  test_case "gives up after the limit"

  # When - waiting on a process that lives on, with no swap
  call wait_for_swap run-1 "${$}"

  # Then - it looked once a second
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "waits" $'sleep 1\nsleep 1\nsleep 1' "$(read_calls)"

  test_case "looks once more after the last wait"

  # Given - a swap that lands as the last second ends
  rm -f -- "${SANDBOX}/calls"
  local LATE_RUN="run-1"

  # When/Then - it's seen
  call wait_for_swap run-1 "${$}"
  expect_equal "status" "0" "${CALL_STATUS}"

  test_case "sees a swap by a helper that has already ended"

  # Given - no process with that ID, and its marker
  rm -f -- "${SANDBOX}/calls"

  # When/Then - it succeeds for its own run, and at once fails for another
  call wait_for_swap run-1 99999999
  expect_equal "own" "0" "${CALL_STATUS}"
  call wait_for_swap run-2 99999999
  expect_equal "another" "1" "${CALL_STATUS}"
  expect_equal "waits" "" "$(read_calls)"

  return 0
}

# Tests a helper that says it worked when it didn't.
test_wrong_module() {
  describe "install_module, with another module in place"
  test_case "checks the module in place, whatever the helper says"

  # Given - a helper that ends well, but left the old module there
  typeset -ga FAILING=(replacement)
  write_modules

  # When/Then - it's a failure
  call install_module "${SANDBOX}/new.so" "${SANDBOX}/build.log"
  expect_equal "old module" "1" "${CALL_STATUS}"
  expect_equal "reason" "${PAM_MODULE_PATH} isn't the module just verified: \
test sudo now" "${last_error}"

  # When/Then - so is one that can't be read
  typeset -ga FAILING=(pam_duo.so)
  call install_module "${SANDBOX}/new.so" "${SANDBOX}/build.log"
  expect_equal "unreadable" "1" "${CALL_STATUS}"

  return 0
}

run_module_tests "install" \
  test_install \
  test_refusals \
  test_refused_proof \
  test_unproven \
  test_wait \
  test_wrong_module
exit "$?"
