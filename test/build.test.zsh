#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves a build runs its steps in order, stops at the first that fails, and
# checks what it needs before it starts.
#
# - Nothing is downloaded or compiled: each step is recorded instead.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# Part of a build step's command, for a test where that step fails.
typeset -g FAILING_STEP=""

# What the stand-in tools report.
typeset -g FREE_GB=9 MACHINE="arm64"

# The versions to build, which `lib/releases.zsh` sets.
typeset -g target_duo="2.3.0" target_openssl="3.5.10"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/build.zsh"
source "${LIB_DIR}/logging.zsh"

# Order: it replaces some of what the modules define, so it follows them.
source "${0:A:h}/build_helpers.zsh"

# Tests a whole build.
test_build() {
  describe "build_module"
  test_case "downloads, unpacks, builds and verifies, in order"

  # Given - one more old log than are kept
  mkdir -- "${LOG_DIR}"
  touch -t 202601010000 "${LOG_DIR}/build-1.log"
  touch -t 202601020000 "${LOG_DIR}/build-2.log"
  touch -t 202601030000 "${LOG_DIR}/build-3.log"

  # When - building
  call build_module "${SANDBOX}/build.log"

  # Then - every step ran once, and the module is where callers look
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "calls" "$(list_expected_calls)" "$(read_build_calls)"
  expect_equal "module" "built" "$(read_if_present "${build_dir}/pam_duo.so")"

  # And - the oldest log is gone
  expect_equal "logs" "build-2.log build-3.log" \
    "$(print -r -- "${LOG_DIR}"/*(N:t))"

  test_case "sets build_dir in this shell, inside the state folder"

  # When/Then - the script can find it to remove it
  expect_equal "folder" "${STATE_DIR}" "${build_dir:h}"
  expect_contains "name" "build." "${build_dir:t}"

  return 0
}

# Tests that a failure stops the build there.
test_build_failures() {
  local failing_step last_call

  describe "build_module, when a step fails"
  test_case "stops at that step"

  for failing_step in "tar zxf" ./Configure build_libs install_dev \
    --with-pam CPPFLAGS; do
    # When - building with one step failing
    typeset -g FAILING_STEP="${failing_step}"
    rm -f -- "${SANDBOX}/calls"
    call build_module "${SANDBOX}/build.log"

    # Then - it fails, and that step was the last
    last_call="${${(f)"$(read_calls)"}[-1]}"
    expect_equal "${failing_step}" "1" "${CALL_STATUS}"
    expect_contains "${failing_step}'s place" "${failing_step}" "${last_call}"
  done

  typeset -g FAILING_STEP=""

  for failing_step in fetch_openssl_checksum fetch_duo_checksum \
    openssl-3.5.10.tar.gz duo_unix-2.3.0.tar.gz verify_module; do
    # When - building with a lookup, a download or the checks failing
    typeset -ga FAILING=("${failing_step}")
    call build_module "${SANDBOX}/build.log"

    # Then - it fails
    expect_equal "${failing_step}" "1" "${CALL_STATUS}"
  done

  return 0
}

# Tests a disk that's nearly full.
test_free_space() {
  describe "build_module, with little space free"
  test_case "stops before it looks anything up, but after making room"

  # Given - too little space, and a folder an earlier build left
  typeset -g FREE_GB=3
  mkdir -- "${STATE_DIR}/build.old"

  # When - building
  call build_module "${SANDBOX}/build.log"
  typeset -g FREE_GB=9

  # Then - it says what it needs, and the folder is gone for the next try
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "only 3 GB is free, and a build needs 4 GB" \
    "${last_error}"
  expect_equal "calls" "" "$(read_calls)"
  expect_equal "state" "" "$(print -r -- "${STATE_DIR}"/*(N:t))"

  return 0
}

# Tests the log names, and which logs are kept.
test_logs() {
  describe "name_build_log and prune_build_logs"
  test_case "keep the newest logs, and nothing else"

  # Given - three build logs, and another file
  mkdir -- "${LOG_DIR}"
  touch -t 202601010000 "${LOG_DIR}/build-1.log"
  touch -t 202601030000 "${LOG_DIR}/build-2.log"
  touch -t 202601020000 "${LOG_DIR}/build-3.log"
  touch -t 202501010000 "${LOG_DIR}/check.log"

  # When - pruning to two
  call prune_build_logs

  # Then - the oldest build log is gone
  expect_equal "logs" "build-2.log build-3.log check.log" \
    "$(print -r -- "${LOG_DIR}"/*(N:t))"

  # When/Then - a new log's name sorts by when it started
  call name_build_log
  expect_equal "name" "" "${CALL_OUTPUT/#${LOG_DIR}\/build-<->-<->.log/}"

  return 0
}

# Tests a build that ends well, but makes nothing.
test_no_module() {
  describe "build_module, with nothing built"
  test_case "says so when the build leaves no module"

  # When - building with nothing left behind
  typeset -ga FAILING=(module)
  call build_module "${SANDBOX}/build.log"

  # Then - it fails, naming the log
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "the build finished, but produced no pam_duo.so; see \
${SANDBOX}/build.log" "${last_error}"

  return 0
}

# Tests what a build needs before it starts.
test_preflight() {
  describe "preflight"
  test_case "passes on a Mac that can build"

  # When/Then - it passes, with nothing said
  call preflight
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  return 0
}

# Tests what stops a build before it starts.
test_preflight_failures() {
  describe "preflight, when it fails"
  test_case "says what's missing"

  # When/Then - another architecture
  typeset -g MACHINE="x86_64"
  call preflight
  expect_equal "architecture" "the build only targets arm64, not x86_64" \
    "${last_error}"
  typeset -g MACHINE="arm64"

  # When/Then - no Command Line Tools
  typeset -ga FAILING=(xcode-select)
  call preflight
  expect_equal "tools" "the Command Line Tools are missing: run xcode-select \
--install" "${last_error}"

  # When/Then - one tool missing
  typeset -ga FAILING=(otool)
  call preflight
  expect_equal "one tool" "otool is missing, and the build needs it" \
    "${last_error}"
  expect_equal "status" "1" "${CALL_STATUS}"

  return 0
}

# Tests what no build should get past.
test_refusals() {
  local step_function

  describe "lib/build.zsh"
  test_case "stops when there's nowhere to build"

  # Given - no state folder
  rm -rf -- "${STATE_DIR:?}"

  # When/Then - building fails before anything is looked up
  call build_module "${SANDBOX}/build.log"
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "couldn't create a build directory in ${STATE_DIR}" \
    "${last_error}"
  expect_equal "calls" "" "$(read_calls)"

  test_case "refuses to run without its arguments"

  # When/Then - calling each function with none
  for step_function in build_duo build_module build_openssl unpack_sources; do
    expect_needs_arguments "${step_function}"
  done

  return 0
}

# Tests the folders of builds that never got to clean up.
test_stale_builds() {
  local -a state_entries

  describe "build_module, after builds that were stopped"
  test_case "removes their folders, and nothing else"

  # Given - two such folders, and other things in the state folder
  mkdir -p -- "${STATE_DIR}"/build.{one,two}/source "${SANDBOX}/linked/inside"
  mkdir -- "${STATE_DIR}/builds"
  : > "${STATE_DIR}/build.file"
  ln -s "${SANDBOX}/linked" "${STATE_DIR}/build.link"

  # When - building
  call build_module "${SANDBOX}/build.log"
  state_entries=("${STATE_DIR}"/*(Non:t))

  # Then - only this build's folder is there, and a link wasn't followed
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_contains "state" " ${build_dir:t} " " ${state_entries[*]} "
  expect_equal "other entries" "build.file build.link builds" \
    "${(j: :)${(@)state_entries:#${build_dir:t}}}"
  expect_equal "linked" "inside" "$(print -r -- "${SANDBOX}"/linked/*(N:t))"

  test_case "builds anyway when one can't be removed"

  # Given - one holding a folder that nobody can open
  mkdir -p -- "${STATE_DIR}/build.locked/source/inside"
  chmod 000 "${STATE_DIR}/build.locked/source"

  # When - building
  call build_module "${SANDBOX}/build.log"
  chmod 755 "${STATE_DIR}/build.locked/source"

  # Then - it's only a warning
  expect_equal "locked status" "0" "${CALL_STATUS}"
  expect_contains "warning" "couldn't remove ${STATE_DIR}/build.locked, left \
by an earlier build" "${CALL_OUTPUT}"

  return 0
}

run_module_tests "build" \
  test_build \
  test_build_failures \
  test_free_space \
  test_logs \
  test_no_module \
  test_preflight \
  test_preflight_failures \
  test_refusals \
  test_stale_builds
exit "$?"
