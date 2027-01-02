# A scratch folder, stand-in settings and captured calls for the module tests.
#
# - A module's test sources the module, `durations` and `logging` where it needs
#   them, and defines its own stand-ins for whatever else the module calls.
#
# - It never sources `lib/paths.zsh`, which `use_test_settings` replaces, so no
#   real path can be reached. With no_unset, a setting missing here stops the
#   test.
#
# - The tools that could reach root, launchd or the network, or start a build,
#   are refused here, so a test that forgets a stand-in fails instead of running
#   the real one. A test replaces the ones it needs after sourcing this.

# Dates print the same wherever the tests run.
typeset -gx TZ=UTC

# What the last `call` printed, on stdout and stderr, and returned.
typeset -g CALL_OUTPUT=""
typeset -gi CALL_STATUS=0

# The stand-ins that fail, by name, for those that ask `succeeds`.
typeset -ga FAILING=()

# The time the stand-in clock shows: 2026-12-23, 04:26:40 UTC.
typeset -gi FAKE_NOW=1798000000

# The folder each test function gets to itself.
typeset -g SANDBOX=""

autoload -Uz is-at-least

# Runs a function in this shell, so the globals it sets can be checked.
call() {
  local call_output
  local -i call_status

  typeset -g last_error=""
  "$@" > "${SANDBOX}/call-output" 2>&1
  call_status="$?"
  call_output="$(< "${SANDBOX}/call-output")"
  typeset -g CALL_OUTPUT="${call_output}"
  typeset -gi CALL_STATUS="${call_status}"

  return 0
}

# Refuses to compile, until a test replaces it.
cc() {
  refuse_real_tool cc

  return "$?"
}

# Refuses to use the network, until a test replaces it.
curl() {
  refuse_real_tool curl

  return "$?"
}

# Checks that a function refuses to run with no arguments.
expect_needs_arguments() {
  if ((${#} != 1)); then
    print -r -- "expect_needs_arguments needs a function" >&2

    return 2
  fi

  call "${1}"
  expect_equal "${1}'s status" "1" "${CALL_STATUS}"
  expect_contains "${1}'s message" "${1} needs" "${CALL_OUTPUT}"

  return 0
}

# Refuses to touch launchd, until a test replaces it.
launchctl() {
  refuse_real_tool launchctl

  return "$?"
}

# Refuses to build, until a test replaces it.
make() {
  refuse_real_tool make

  return "$?"
}

# Replaces the scratch folder with an empty one, and points the settings at it.
#
# - A test can't run without it, so a failure stops the whole file.
make_sandbox() {
  local sandbox

  remove_sandbox

  if ! sandbox="$(mktemp -d "${${TMPDIR:-/tmp}%/}/module-test.XXXXXX")"; then
    print -r -- "the module tests need a scratch folder" >&2

    exit 1
  fi

  typeset -g SANDBOX="${sandbox:A}"

  if ! mkdir -- "${SANDBOX}/state"; then
    print -r -- "the module tests need a state folder" >&2

    exit 1
  fi

  typeset -ga FAILING=()
  use_test_settings

  return 0
}

# Prints what the stand-ins recorded, one call a line.
read_calls() {
  read_if_present "${SANDBOX}/calls"

  return "$?"
}

# Prints a file, or nothing if it isn't there.
read_if_present() {
  if ((${#} != 1)); then
    print -r -- "read_if_present needs a file" >&2

    return 2
  fi

  if [[ -e ${1} ]]; then
    cat -- "${1}"
  fi

  return 0
}

# Records that a stand-in was called, in a file, as many run in `$( )` or in the
# background.
record_call() {
  print -r -- "$*" >> "${SANDBOX}/calls"

  return "$?"
}

# Fails for a tool no test replaced, with a status none of the modules return.
refuse_real_tool() {
  print -r -- "a module test must not run the real ${1:-tool}" >&2

  return 97
}

# Removes the scratch folder, if there is one.
remove_sandbox() {
  if [[ -n ${SANDBOX} ]]; then
    rm -rf -- "${SANDBOX:?}"
  fi

  typeset -g SANDBOX=""

  return 0
}

# Runs each test function in a scratch folder of its own, then prints totals.
#
# - One the list leaves out fails, as it would otherwise pass by never running.
run_module_tests() {
  if ((${#} < 2)); then
    print -r -- "run_module_tests needs a name and test functions" >&2

    return 2
  fi

  local module_test
  local module_name="${1}"
  local -a defined_tests=("${(@M)${(@ok)functions}:#test_*}")

  shift
  defined_tests=("${(@)${(@)defined_tests:|argv}:#test_case}")
  describe "${module_name}"
  expect_equal "tests left out" "" "${defined_tests[*]}"

  for module_test in "$@"; do
    make_sandbox
    "${module_test}"
  done

  finish_checks "${module_name}"

  return "$?"
}

# Succeeds unless the test named this stand-in in FAILING.
succeeds() {
  if [[ -n ${FAILING[(re)${1}]:-} ]]; then
    return 1
  fi

  return 0
}

# Refuses to become root, until a test replaces it.
sudo() {
  refuse_real_tool sudo

  return "$?"
}

# Sets the addresses, versions and names.
use_test_addresses() {
  typeset -g AGENT_LABEL="test.agent"
  typeset -g DOMAIN="gui/test"
  typeset -g DUO_CHECKSUMS_URL="https://duo.test/checksums"
  typeset -g DUO_DOWNLOAD_URL="https://duo.test/download"
  typeset -g DUO_RELEASES_URL="https://duo.test/releases"
  typeset -g NTFY_URL="https://ntfy.test"
  typeset -g OPENSSL_DOWNLOAD_URL="https://openssl.test/download"
  typeset -g OPENSSL_RELEASES_URL="https://openssl.test/releases"
  typeset -g OPENSSL_SERIES="4.2"
  typeset -g OPENSSL_SUPPORT_ENDS="2031-05-09"
  typeset -g USER_PATHS_PATTERN="/opt/homebrew|/Users/"

  return 0
}

# Sets the limits.
use_test_limits() {
  typeset -g ALERT_TIMEOUT_SECONDS=11
  typeset -g CHECK_HOUR=6
  typeset -g CHECK_LOCK_WAIT_SECONDS=13
  typeset -g DOWNLOAD_TIMEOUT_SECONDS=33
  typeset -g KEPT_BUILD_LOGS=2
  typeset -g LOCK_TEST_SECONDS=2
  typeset -g LOOKUP_TIMEOUT_SECONDS=22
  typeset -g MAX_RELEASE_PAGES=3
  typeset -g MIN_FREE_GB=4
  typeset -g MORATORIUM_DAYS=5
  typeset -g NETWORK_RETRIES=2
  typeset -g OPENSSL_SUPPORT_FAILURE_DAYS=29
  typeset -g OPENSSL_SUPPORT_WARNING_DAYS=90
  typeset -g REALERT_FAILURE_SECONDS=50
  typeset -g REALERT_SECONDS=100
  typeset -g RELEASES_PER_PAGE=50
  typeset -g SHOWN_BUILD_LOG_LINES=3
  typeset -g SHOWN_CHECK_LOG_LINES=4
  typeset -g SHOWN_INSTALL_LOG_LINES=2
  typeset -g STALE_CHECK_SECONDS=1000
  typeset -g SWAP_WAIT_SECONDS=3
  typeset -g UPDATE_LOCK_WAIT_SECONDS=12

  return 0
}

# Sets the paths, which are inside the sandbox unless a module only prints them.
use_test_paths() {
  typeset -g AGENT_PLIST="${SANDBOX}/agent.plist"
  typeset -g BUILD_LOCK_FILE="${SANDBOX}/state/lock"
  typeset -g CLEAN_PATH="/usr/bin:/bin"
  typeset -g CONFIRMED_FLAG="${SANDBOX}/confirmed"
  typeset -g DUO_CONFIG_DIRECTORY="/test/duo"
  typeset -g DUO_PREFIX="/test/prefix"
  typeset -g HELPER_OWNER_MODE="test:700"
  typeset -g HELPER_PATH="${SANDBOX}/libexec/helper"
  typeset -g HELPER_SOURCE="${SANDBOX}/repo-helper"
  typeset -g LOG_DIR="${SANDBOX}/logs"
  typeset -g OPENSSL_DIRECTORY="/test/duo/ssl"
  typeset -g OPENSSL_PREFIX="/test/openssl"
  typeset -g PAM_DIRECTORY="/test/pam"
  typeset -g PAM_MODULE_PATH="${SANDBOX}/pam_duo.so"
  typeset -g STATE_DIR="${SANDBOX}/state"
  typeset -g SUDO_CONFIG_FILE="${SANDBOX}/sudo"
  typeset -g SUDO_LOCAL_CONFIG_FILE="${SANDBOX}/sudo_local"
  typeset -g SWAPPED_FLAG="${PAM_MODULE_PATH}.swapped"
  typeset -g TOPIC_FILE="${SANDBOX}/topic"
  typeset -g TOUCH_ID_MODULE_PATH="${SANDBOX}/pam_tid.so.2"

  return 0
}

# Sets what the modules read from `lib/paths.zsh`, none of it naming anything
# real.
#
# - Each one differs from the real setting, so a module that writes a value out
#   instead of reading its setting fails a test. test/paths.test.zsh checks it.
use_test_settings() {
  use_test_addresses
  use_test_limits
  use_test_paths

  return 0
}

# Removes the scratch folder however the run ends. zsh skips EXIT on a signal
# unless the signal's own trap exits.
trap 'remove_sandbox' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
