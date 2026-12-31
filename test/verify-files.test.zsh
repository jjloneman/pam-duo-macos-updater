#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the checks on a module with real compiled files and the real tools,
# where test/verify.test.zsh plays each tool's bad answer.
#
# - Where a module is installed, it must pass too. CI has none, so that check
#   only runs locally, and reads the module without changing it.

# The module this Mac uses, if it has one.
typeset -gr INSTALLED_MODULE="/usr/local/lib/pam/pam_duo.so"

typeset -gr REPO_ROOT="${0:A:h:h}"

# The versions a module must hold, which `lib/releases.zsh` sets.
typeset -g target_duo="2.3.0" target_openssl="3.5.9"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${REPO_ROOT}/lib/logging.zsh"
source "${REPO_ROOT}/lib/pam_module.zsh"
source "${REPO_ROOT}/lib/verify.zsh"

# Runs the real compiler, as nothing it builds here leaves the sandbox.
cc() {
  command cc "$@"

  return "$?"
}

# Compiles a module from C, in the sandbox.
#
# - It takes the source, then any more arguments for the compiler.
compile_module() {
  if ((${#} == 0)); then
    print -r -- "compile_module needs C source" >&2

    return 2
  fi

  print -r -- "${1}" > "${SANDBOX}/module.c"

  if ! command cc -arch arm64 -bundle -o "${SANDBOX}/module.so" \
    "${SANDBOX}/module.c" "${@[2,-1]}"; then
    fail_check "fixture" "it didn't compile"
  fi

  return 0
}

# Prints one of the real settings, from a shell of its own, so none of the rest
# replaces a sandbox's.
read_real_setting() {
  /bin/zsh -fc 'source "${1}/durations.zsh"
    source "${1}/paths.zsh"
    print -r -- "${(P)2}"' read_real_setting "${REPO_ROOT}/lib" "${1:?}"

  return "$?"
}

# Tests the module this Mac uses, at whatever versions it has.
test_installed_module() {
  describe "verify_module, on the installed module"

  if [[ ! -e ${INSTALLED_MODULE} ]]; then
    print -r -- "skipped: no module at ${INSTALLED_MODULE}, as on CI"

    return 0
  fi

  test_case "passes it"

  # Given - a copy of it, its own versions, and the real rules
  use_real_rules
  cp -- "${INSTALLED_MODULE}" "${SANDBOX}/module.so"
  call read_module_versions "${SANDBOX}/module.so"
  expect_equal "versions" "0" "${CALL_STATUS}"
  typeset -g target_duo="${module_duo}" target_openssl="${module_openssl}"

  # When/Then - it passes every check
  call verify_module "${SANDBOX}/module.so"
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "reason" "" "${last_error}"

  return 0
}

# Tests a module linked to a library this user can write to.
test_unsafe_library() {
  local exported="int pam_sm_authenticate(void)"

  describe "verify_libraries, on real files"
  test_case "refuses a library outside /usr/lib"

  # Given - the real rules, and a module linked to a library in the sandbox
  use_real_rules
  print -r -- "int elsewhere(void) { return 1; }" > "${SANDBOX}/elsewhere.c"
  command cc -arch arm64 -dynamiclib -o "${SANDBOX}/libelsewhere.dylib" \
    "${SANDBOX}/elsewhere.c"
  compile_module "int elsewhere(void); ${exported} { return elsewhere(); }" \
    "-L${SANDBOX}" -lelsewhere

  # When/Then - it's refused
  call verify_libraries "${SANDBOX}/module.so"
  expect_equal "library" "1" "${CALL_STATUS}"
  expect_contains "library's reason" "libelsewhere.dylib" "${last_error}"

  return 0
}

# Tests the paths built into a module.
test_unsafe_paths() {
  local exported="int pam_sm_authenticate(void)"

  describe "verify_paths, on real files"
  test_case "refuses a path this user can write to"

  # Given - the real rules, and a module with one of Homebrew's built in
  use_real_rules
  compile_module "const char *path = \"/opt/homebrew/etc/openssl@3\";
${exported} { return path != 0; }"

  # When/Then - it's refused
  call verify_paths "${SANDBOX}/module.so"
  expect_equal "path" "1" "${CALL_STATUS}"
  expect_contains "path's reason" "/opt/homebrew/etc/openssl@3" "${last_error}"

  test_case "refuses a module without OpenSSL's root-owned folder"

  # Given - one with some other text
  compile_module "const char *note = \"some text inside the module\";
${exported} { return note != 0; }"

  # When/Then - it's refused
  call verify_paths "${SANDBOX}/module.so"
  expect_equal "folder" "1" "${CALL_STATUS}"
  expect_contains "folder's reason" "isn't under" "${last_error}"

  return 0
}

# Uses the real rules for what a module may hold.
use_real_rules() {
  local openssl_directory user_paths_pattern

  openssl_directory="$(read_real_setting OPENSSL_DIRECTORY)"
  user_paths_pattern="$(read_real_setting USER_PATHS_PATTERN)"
  expect_contains "real pattern" "/opt/homebrew|" "${user_paths_pattern}"
  typeset -g OPENSSL_DIRECTORY="${openssl_directory}"
  typeset -g USER_PATHS_PATTERN="${user_paths_pattern}"

  return 0
}

run_module_tests "verify files" \
  test_installed_module \
  test_unsafe_library \
  test_unsafe_paths
exit "$?"
