#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves when a module is built or installed, in what order, and what stops it.
#
# - Every other module is a stand-in that prints its name, so the output is the
#   order things ran in.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What the other modules set.
typeset -g build_dir="/build"
typeset -g installed_duo="2.3.0" installed_openssl="3.5.9"
typeset -g target_duo="2.3.0" target_openssl="3.5.10"

# What an update that's ready prints before it's built, and what a build then
# prints.
typeset -gra BUILD_STEPS=(
  "take_lock 12"
  load_installed_versions
  choose_targets
  "targets. Build log: /log"
  "build /log"
)
typeset -gra LOAD_STEPS=("load 12345" choose_targets "held releases")

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/update.zsh"

# Order: it stands in for what the module calls, so it follows it.
source "${0:A:h}/update_helpers.zsh"

# Tests building without installing.
test_build() {
  describe "build_or_rebuild build"
  test_case "builds, and installs nothing"

  # Given - a module, and an update that's ready
  : > "${PAM_MODULE_PATH}"

  # When - building
  call build_or_rebuild build false false

  # Then - it needs no terminal or helper, and never installs
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "${(F)LOAD_STEPS}
preflight
${(F)BUILD_STEPS}
Built and verified. Nothing was installed." "${CALL_OUTPUT}"

  test_case "counts every release as old when told to ignore the moratorium"

  # When/Then - the cutoff is now
  call build_or_rebuild build true false
  expect_contains "output" "Ignoring the 5-day moratorium, as requested.
load ${FAKE_NOW}" "${CALL_OUTPUT}"

  return 0
}

# Tests that each failure stops a build there.
test_build_failures() {
  local failing_step

  describe "build_or_rebuild build, when a step fails"
  test_case "stops at that step"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  for failing_step in load_release_state choose_targets preflight take_lock \
    load_installed_versions build_module; do
    # When - building with one step failing
    typeset -ga FAILING=("${failing_step}")
    call build_or_rebuild build false false

    # Then - it fails before saying it built anything
    expect_equal "build, ${failing_step}" "1" "${CALL_STATUS}"
    expect_missing "build, ${failing_step}'s output" "Built" "${CALL_OUTPUT}"
  done

  return 0
}

# Tests a module that has nothing newer.
test_nothing_ready() {
  describe "build_or_rebuild, with nothing ready"
  test_case "stops when nothing's ready, unless told to reinstall"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  # When/Then - there's nothing to do
  typeset -ga FAILING=(is_update_ready)
  call build_or_rebuild build false false
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "${(F)LOAD_STEPS}
Already up to date: OpenSSL 3.5.9, duo_unix 2.3.0. Use --reinstall to rebuild \
anyway." "${CALL_OUTPUT}"

  # When/Then - it builds all the same
  call build_or_rebuild build false true
  expect_contains "reinstall" "build /log" "${CALL_OUTPUT}"

  return 0
}

# Tests `update` with a release to install.
test_ready_update() {
  describe "update_if_ready, with a release ready"
  test_case "installs a release that's ready, and fails when that does"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  # When/Then - it installs
  call update_if_ready
  expect_equal "ready" "0" "${CALL_STATUS}"
  expect_contains "ready's output" "today installed" "${CALL_OUTPUT}"

  # When/Then - the install or the lookup fails
  typeset -ga FAILING=(install_module)
  call update_if_ready
  expect_equal "install" "1" "${CALL_STATUS}"
  typeset -ga FAILING=(load_release_state)
  call update_if_ready
  expect_equal "lookup" "1" "${CALL_STATUS}"

  return 0
}

# Tests installing what was built.
test_rebuild() {
  describe "build_or_rebuild rebuild"
  test_case "checks what it needs first, then builds and installs"

  # Given - a module, and alerts, two of them about an update
  : > "${PAM_MODULE_PATH}"
  touch -- "${STATE_DIR}"/alerted-{helper-problem,update-ready-1,update-ready-2}

  # When - rebuilding
  call build_or_rebuild rebuild false false

  # Then - it's in order, and only the alerts about an update are gone
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "${(F)LOAD_STEPS}
is_terminal_attached
preflight
is_helper_current
is_touch_id_kept_out
${(F)BUILD_STEPS}
install /build/pam_duo.so /log
today installed OpenSSL 3.5.10 and duo_unix 2.3.0" "${CALL_OUTPUT}"
  expect_equal "alerts" "alerted-helper-problem" \
    "$(print -r -- "${STATE_DIR}"/*(N:t))"

  test_case "says a terminal is needed"

  # When/Then - there isn't one
  typeset -ga FAILING=(is_terminal_attached)
  call build_or_rebuild rebuild false false
  expect_equal "reason" \
    "installing needs a terminal, for the Duo approvals" "${last_error}"

  return 0
}

# Tests that each failure stops an install there.
test_rebuild_failures() {
  local failing_step
  local -a output_lines

  # What each step prints, where that isn't its name.
  local -A step_lines=(
    build_module "build /log"
    install_module "install /build/pam_duo.so /log"
    load_release_state "load 12345"
    take_lock "take_lock 12"
  )

  describe "build_or_rebuild rebuild, when a step fails"
  test_case "stops at that step"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  for failing_step in load_release_state is_terminal_attached preflight \
    is_helper_current is_touch_id_kept_out take_lock \
    load_installed_versions build_module install_module; do
    # When - rebuilding with one step failing
    typeset -ga FAILING=("${failing_step}")
    call build_or_rebuild rebuild false false
    output_lines=("${(@f)CALL_OUTPUT}")

    # Then - that step was the last, but for saying why
    expect_equal "rebuild, ${failing_step}" "1" "${CALL_STATUS}"
    expect_equal "rebuild, ${failing_step}'s place" \
      "${step_lines[${failing_step}]:-${failing_step}}" \
      "${${(@)output_lines:#pam-duo-macos-updater: *}[-1]}"
    expect_missing "rebuild, ${failing_step}'s log" "installed OpenSSL" \
      "${CALL_OUTPUT}"
  done

  return 0
}

# Tests calls that can't do anything.
test_refusals() {
  describe "lib/update.zsh"
  test_case "refuses without a module, or its arguments"

  # When/Then - there's no module to update
  call build_or_rebuild rebuild false true
  expect_equal "module" "1" "${CALL_STATUS}"
  expect_equal "module's output" "pam-duo-macos-updater: ${PAM_MODULE_PATH} \
isn't installed yet; follow the playbook first" "${CALL_OUTPUT}"

  # When/Then - calling each function with none
  expect_needs_arguments build_only
  expect_needs_arguments build_or_rebuild
  expect_needs_arguments is_build_needed
  expect_needs_arguments load_targets
  expect_needs_arguments rebuild_now

  return 0
}

# Tests `update` with a daily job that isn't watching.
test_unmonitored_update() {
  describe "update_if_ready, unmonitored"
  test_case "fails for a job that isn't watching, once the rest is done"

  # Given - a module
  : > "${PAM_MODULE_PATH}"

  # When/Then - nothing's ready
  typeset -ga FAILING=(is_update_ready warn_if_unmonitored)
  call update_if_ready
  expect_equal "up to date" "1" "${CALL_STATUS}"
  expect_contains "up to date's output" "is up to date" "${CALL_OUTPUT}"

  # When/Then - an update is installed first
  typeset -ga FAILING=(warn_if_unmonitored)
  call update_if_ready
  expect_equal "installed" "1" "${CALL_STATUS}"
  expect_contains "installed's output" "today installed" "${CALL_OUTPUT}"

  return 0
}

# Tests what `update` runs.
test_update() {
  describe "update_if_ready"
  test_case "does nothing on a Mac with no module"

  # When/Then - it's quiet, and that's no failure
  call update_if_ready
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  test_case "says so when the module is up to date"

  # Given - a module, and nothing ready
  : > "${PAM_MODULE_PATH}"
  typeset -ga FAILING=(is_update_ready)

  # When/Then - it stops there
  call update_if_ready
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "warn_if_unmonitored
${(F)LOAD_STEPS}
series checked
Duo module is up to date: OpenSSL 3.5.9, duo_unix 2.3.0" "${CALL_OUTPUT}"

  return 0
}

run_module_tests "update" \
  test_build \
  test_build_failures \
  test_nothing_ready \
  test_ready_update \
  test_rebuild \
  test_rebuild_failures \
  test_refusals \
  test_unmonitored_update \
  test_update
exit "$?"
