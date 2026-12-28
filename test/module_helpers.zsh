# A scratch folder, stand-in settings and captured calls for the module tests.
#
# - A module's test sources the module, `durations` and `logging` where it needs
#   them, and defines its own stand-ins for whatever else the module calls.
#
# - It never sources `lib/paths.zsh`, which `use_test_settings` replaces, so no
#   real path can be reached. With no_unset, a setting missing here stops the
#   test.

# Dates print the same wherever the tests run.
typeset -gx TZ=UTC

# What the last `call` printed, on stdout and stderr, and returned.
typeset -g CALL_OUTPUT=""
typeset -gi CALL_STATUS=0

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

  use_test_settings

  return 0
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

# Removes the scratch folder, if there is one.
remove_sandbox() {
  if [[ -n ${SANDBOX} ]]; then
    rm -rf -- "${SANDBOX:?}"
  fi

  typeset -g SANDBOX=""

  return 0
}

# Runs each test function in a scratch folder of its own, then prints totals.
run_module_tests() {
  if ((${#} < 2)); then
    print -r -- "run_module_tests needs a name and test functions" >&2

    return 2
  fi

  local module_test
  local module_name="${1}"

  shift

  for module_test in "$@"; do
    make_sandbox
    "${module_test}"
  done

  finish_checks "${module_name}"

  return "$?"
}

# Sets what the modules read from `lib/paths.zsh`, all inside the sandbox.
use_test_settings() {
  typeset -g ALERT_TIMEOUT_SECONDS=11
  typeset -g CLEAN_PATH="/usr/bin:/bin"
  typeset -g DOWNLOAD_TIMEOUT_SECONDS=33
  typeset -g DUO_CHECKSUMS_URL="https://duo.test/checksums"
  typeset -g DUO_RELEASES_URL="https://duo.test/releases"
  typeset -g LOOKUP_TIMEOUT_SECONDS=22
  typeset -g MORATORIUM_DAYS=7
  typeset -g NETWORK_RETRIES=2
  typeset -g NTFY_URL="https://ntfy.test"
  typeset -g OPENSSL_RELEASES_URL="https://openssl.test/releases"
  typeset -g OPENSSL_SERIES="3.5"
  typeset -g OPENSSL_SUPPORT_ENDS="2030-04-08"
  typeset -g OPENSSL_SUPPORT_WARNING_DAYS=180
  typeset -g PAM_MODULE_PATH="${SANDBOX}/pam_duo.so"
  typeset -g REALERT_SECONDS=100
  typeset -g RELEASES_PER_PAGE=50
  typeset -g SHOWN_BUILD_LOG_LINES=20
  typeset -g SHOWN_INSTALL_LOG_LINES=5
  typeset -g STATE_DIR="${SANDBOX}/state"
  typeset -g SWAPPED_FLAG="${SANDBOX}/swapped"
  typeset -g TOPIC_FILE="${SANDBOX}/topic"

  return 0
}

# Removes the scratch folder however the run ends. zsh skips EXIT on a signal
# unless the signal's own trap exits.
trap 'remove_sandbox' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
