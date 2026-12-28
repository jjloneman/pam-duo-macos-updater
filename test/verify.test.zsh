#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves each check refuses a module it should, and that a good one passes them
# all.
#
# - The good module is compiled from test/fixtures/module, and checked with the
#   real tools. Each bad result comes from a stand-in for one tool.

typeset -gr FIXTURE_SOURCE="${0:A:h}/fixtures/module/pam_duo_fixture.c"
typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What a stand-in tool prints instead of running, by the tool's name.
typeset -gA TOOL_OUTPUT=()

# The versions the fixture holds, which `lib/releases.zsh` sets.
typeset -g target_duo="2.3.0" target_openssl="3.5.9"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/pam_module.zsh"
source "${LIB_DIR}/verify.zsh"

# Runs the real compiler, as nothing it builds here leaves the sandbox.
cc() {
  use_tool cc "$@"

  return "$?"
}

# Runs the real tool, unless a test says what it finds.
file() {
  use_tool file "$@"

  return "$?"
}

# Compiles the good module, with the settings it was built for.
make_module() {
  typeset -g OPENSSL_DIRECTORY="/etc/duo/ssl"
  typeset -gA TOOL_OUTPUT=()

  if ! command cc -arch arm64 -bundle -o "${PAM_MODULE_PATH}" \
    "${FIXTURE_SOURCE}"; then
    fail_check "fixture" "it didn't compile"
  fi

  return 0
}

# Runs the real tool, unless a test says what it finds.
nm() {
  use_tool nm "$@"

  return "$?"
}

# Runs the real tool, unless a test says what it finds.
otool() {
  use_tool otool "$@"

  return "$?"
}

# Runs the real tool, unless a test says what it finds.
strings() {
  use_tool strings "$@"

  return "$?"
}

# Tests tools that fail, whose empty output would look clean.
test_failed_tools() {
  describe "verify_module, when a tool fails"
  test_case "refuses when a tool fails, as no output looks clean"

  # When/Then - otool fails
  make_module
  typeset -ga FAILING=(otool)
  call verify_module "${PAM_MODULE_PATH}"
  expect_equal "otool" "couldn't list the libraries ${PAM_MODULE_PATH} loads" \
    "${last_error}"

  # When/Then - strings fails
  typeset -ga FAILING=(strings)
  call verify_module "${PAM_MODULE_PATH}"
  expect_equal "strings" "couldn't read the text inside ${PAM_MODULE_PATH}" \
    "${last_error}"

  return 0
}

# Tests a module that nothing is wrong with.
test_good_module() {
  describe "verify_module"
  test_case "accepts a good module, and leaves its versions behind"

  # Given - one, and no versions read yet
  make_module
  typeset -g module_duo="" module_openssl=""

  # When - verifying it
  call verify_module "${PAM_MODULE_PATH}"

  # Then - it passes with nothing said, and its versions can be read
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"
  expect_equal "versions" "3.5.9 2.3.0" "${module_openssl} ${module_duo}"

  return 0
}

# Tests that a module that links but doesn't load is refused.
test_load() {
  describe "verify_module_loads"
  test_case "refuses a file that isn't a module"

  # Given - a text file
  print -r -- "text" > "${PAM_MODULE_PATH}"

  # When/Then - it doesn't load
  call verify_module_loads "${PAM_MODULE_PATH}"
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "${PAM_MODULE_PATH} doesn't load, so sudo couldn't \
load it either" "${last_error}"

  test_case "refuses when the test program doesn't compile"

  # When/Then - the module is never tried
  typeset -ga FAILING=(cc)
  call verify_module_loads "${PAM_MODULE_PATH}"
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "couldn't compile the module load test" "${last_error}"

  return 0
}

# Tests calls with no module.
test_needs_module() {
  local verify_step

  describe "lib/verify.zsh"
  test_case "refuses to run without a module"

  # When/Then - calling each function with none
  for verify_step in verify_architecture verify_exports verify_libraries \
    verify_module verify_module_loads verify_paths verify_versions; do
    expect_needs_arguments "${verify_step}"
  done

  return 0
}

# Tests what each check refuses, and that the rest never hide it.
test_refused_modules() {
  local tool
  local -A outputs=(
    file "Mach-O 64-bit bundle x86_64"
    nm "0000 T _other"
    otool "module:
	/usr/lib/libSystem.B.dylib
	/opt/homebrew/lib/libssl.dylib"
    strings "OpenSSL 3.5.9
/opt/homebrew/etc"
  )
  local -A reasons=(
    file "isn't an arm64 module"
    nm "doesn't export pam_sm_authenticate"
    otool "loads libraries outside /usr/lib: 	/opt/homebrew/lib/libssl.dylib"
    strings "has user-writable paths built in: /opt/homebrew/etc"
  )

  describe "verify_module, refusing a module"
  test_case "says what each tool found"

  for tool in "${(@ko)outputs}"; do
    # Given - a good module, and one tool that finds something wrong
    make_module
    typeset -gA TOOL_OUTPUT=("${tool}" "${outputs[${tool}]}")

    # When/Then - it's refused for that
    call verify_module "${PAM_MODULE_PATH}"
    expect_equal "${tool}" "1" "${CALL_STATUS}"
    expect_equal "${tool}'s reason" "${PAM_MODULE_PATH} ${reasons[${tool}]}" \
      "${last_error}"
  done

  return 0
}

# Tests settings a module doesn't match.
test_wrong_settings() {
  describe "verify_module, against the settings"
  test_case "refuses another OpenSSL folder"

  # Given - a good module, built for a folder that isn't the one set
  make_module
  typeset -g OPENSSL_DIRECTORY="/somewhere/else"

  # When/Then - it's refused
  call verify_module "${PAM_MODULE_PATH}"
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "${PAM_MODULE_PATH}'s OpenSSL config isn't under \
/somewhere/else" "${last_error}"

  return 0
}

# Tests a module with other versions.
test_wrong_versions() {
  local target_duo="2.4.0"

  describe "verify_module, against the versions wanted"
  test_case "refuses other versions, or none"

  # Given - a good module that isn't the version wanted
  make_module

  # When/Then - it's refused, naming both
  call verify_module "${PAM_MODULE_PATH}"
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "${PAM_MODULE_PATH} has OpenSSL 3.5.9 and duo_unix \
2.3.0, not 3.5.9 and 2.4.0" "${last_error}"

  # When/Then - a module with no versions in it is refused too
  call verify_versions "${SANDBOX}/missing.so"
  expect_equal "missing" "1" "${CALL_STATUS}"

  return 0
}

# Runs a tool, unless the test says it fails, or what it prints.
use_tool() {
  if ! succeeds "${1}"; then
    return 1
  fi

  if [[ -n ${TOOL_OUTPUT[${1}]:-} ]]; then
    print -r -- "${TOOL_OUTPUT[${1}]}"

    return 0
  fi

  command "$@"

  return "$?"
}

run_module_tests "verify" \
  test_failed_tools \
  test_good_module \
  test_load \
  test_needs_module \
  test_refused_modules \
  test_wrong_settings \
  test_wrong_versions
exit "$?"
