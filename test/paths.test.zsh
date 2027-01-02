#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the settings hold the values a person signed off, and can't be changed
# from outside.
#
# - Each load runs in a shell of its own, as the settings are read-only.

# Each setting that's the same on every Mac, and its value.
#
# - Changing one is a decision, so it has to be changed here too.
typeset -grA FIXED_SETTINGS=(
  AGENT_LABEL "io.github.jjloneman.pam-duo-macos-updater-check"
  ALERT_TIMEOUT_SECONDS 30
  CHECK_HOUR 10
  CHECK_LOCK_WAIT_SECONDS 3600
  CLEAN_PATH "/usr/bin:/bin:/usr/sbin:/sbin"
  CONFIRMED_FLAG "/var/run/pam-duo-macos-updater-confirmed"
  DOWNLOAD_TIMEOUT_SECONDS 600
  DUO_CHECKSUMS_URL "https://duo.com/docs/checksums"
  DUO_CONFIG_DIRECTORY "/etc/duo"
  DUO_DOWNLOAD_URL "https://dl.duosecurity.com"
  DUO_PREFIX "/usr/local"
  DUO_RELEASES_URL "https://api.github.com/repos/duosecurity/duo_unix/releases"
  DUO_REPO_URL "https://api.github.com/repos/duosecurity/duo_unix"
  HELPER_OWNER_MODE "root:755"
  HELPER_PATH "/usr/local/libexec/pam-duo-macos-updater-root"
  KEPT_BUILD_LOGS 5
  LOCK_TEST_SECONDS 1
  LOOKUP_TIMEOUT_SECONDS 60
  MAX_RELEASE_PAGES 20
  MIN_FREE_GB 2
  MORATORIUM_DAYS 7
  NETWORK_RETRIES 3
  NTFY_URL "https://ntfy.sh"
  OPENSSL_DIRECTORY "/etc/duo/ssl"
  OPENSSL_DOWNLOAD_URL
  "https://github.com/openssl/openssl/releases/download"
  OPENSSL_PREFIX "/usr/local/duo-openssl"
  OPENSSL_RELEASES_URL "https://api.github.com/repos/openssl/openssl/releases"
  OPENSSL_REPO_URL "https://api.github.com/repos/openssl/openssl"
  OPENSSL_SERIES 3.5
  OPENSSL_SITE_URL "https://github.com/openssl/openssl"
  OPENSSL_SUPPORT_ENDS 2030-04-08
  OPENSSL_SUPPORT_FAILURE_DAYS 30
  OPENSSL_SUPPORT_WARNING_DAYS 180
  PAM_DIRECTORY "/usr/local/lib/pam"
  PAM_MODULE_PATH "/usr/local/lib/pam/pam_duo.so"
  REALERT_FAILURE_SECONDS 72000
  REALERT_SECONDS 604800
  RELEASES_PER_PAGE 100
  SHOWN_BUILD_LOG_LINES 20
  SHOWN_CHECK_LOG_LINES 5
  SHOWN_INSTALL_LOG_LINES 5
  STALE_CHECK_SECONDS 259200
  SUDO_CONFIG_FILE "/etc/pam.d/sudo"
  SUDO_LOCAL_CONFIG_FILE "/etc/pam.d/sudo_local"
  SWAPPED_FLAG "/usr/local/lib/pam/pam_duo.so.swapped"
  SWAP_WAIT_SECONDS 30
  TOUCH_ID_MODULE_PATH "/usr/lib/pam/pam_tid.so.2"
  UPDATE_LOCK_WAIT_SECONDS 300
  USER_PATHS_PATTERN
  "/opt/homebrew|/Users/|duo-build|Cellar|/usr/local/Homebrew"
)

# The helper, which repeats four of the paths.
typeset -gr HELPER_FILE="${0:A:h:h}/libexec/pam-duo-macos-updater-root"

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# The settings that depend on where the home folder and repo are, or the user.
typeset -gra PLACED_SETTINGS=(
  AGENT_PLIST
  BUILD_LOCK_FILE
  DOMAIN
  HELPER_SOURCE
  LOG_DIR
  STATE_DIR
  TOPIC_FILE
)

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"

# Lists every setting's name, one a line.
list_setting_names() {
  sed -nE 's/^typeset -gri? ([A-Z_]+)(=.*)?$/\1/p' "${LIB_DIR}/paths.zsh"

  return "$?"
}

# Loads the settings with a stand-in home, then runs the code given.
#
# - The folder is passed as an argument, so any character in it is safe.
load_and_run() {
  if ((${#} != 1)); then
    print -r -- "load_and_run needs code to run" >&2

    return 2
  fi

  HOME="${SANDBOX}/home" /bin/zsh -fc "source \"\${1}/durations.zsh\"
    source \"\${1}/paths.zsh\"
    ${1}" load_and_run "${LIB_DIR}"

  return "$?"
}

# Prints the line that sets a name, without how it's declared.
read_setting() {
  if ((${#} != 2)); then
    print -r -- "read_setting needs a name and a file" >&2

    return 2
  fi

  sed -nE "s/^typeset -gr (${1}=)/\\1/p" "${2}"

  return "$?"
}

# Tests that a setting that can't be worked out stops the load.
test_failed_load() {
  local failing_word

  describe "lib/paths.zsh, when a duration can't be worked out"
  test_case "stops partway, for each duration"

  for failing_word in hours=20 days=7 days=3; do
    # When - loading it with a to_seconds that fails for one
    call /bin/zsh -fc "to_seconds() { [[ \${1} != '${failing_word}' ]]; }
      source \"\${1}/paths.zsh\"" test_failed_load "${LIB_DIR}"

    # Then - the load fails, so the script can stop
    expect_equal "${failing_word}" "1" "${CALL_STATUS}"
  done

  return 0
}

# Tests that the helper's own copies match.
test_helper_copies() {
  local setting_name

  describe "lib/paths.zsh and the helper"
  test_case "name the same module, markers and OpenSSL folder"

  for setting_name in CONFIRMED_FLAG OPENSSL_DIRECTORY PAM_MODULE_PATH \
    SWAPPED_FLAG; do
    # When - reading the line that sets it here
    call read_setting "${setting_name}" "${LIB_DIR}/paths.zsh"

    # Then - it has a value, and the helper's line is the same
    expect_contains "${setting_name}" "${setting_name}=\"" "${CALL_OUTPUT}"
    expect_equal "${setting_name} in the helper" "${CALL_OUTPUT}" \
      "$(read_setting "${setting_name}" "${HELPER_FILE}")"
  done

  return 0
}

# Tests that the build is configured for the folder the module goes in.
test_module_folder() {
  describe "lib/paths.zsh, on where the module goes"
  test_case "names the same folder for the build and the install"

  # When - loading both settings
  call load_and_run 'print -r -- "${PAM_MODULE_PATH:h}"
    print -r -- "${PAM_DIRECTORY}"'

  # Then - the module is directly inside the build's folder
  expect_equal "folders" "/usr/local/lib/pam
/usr/local/lib/pam" "${CALL_OUTPUT}"

  return 0
}

# Tests the values, and that nothing outside changes them.
test_settings() {
  local setting_name
  local -a checked_names=("${(@k)FIXED_SETTINGS}" "${PLACED_SETTINGS[@]}")

  describe "lib/paths.zsh"
  test_case "holds the values a person chose"

  # When/Then - every setting is one of those checked here
  expect_equal "names" "${(F)${(@o)checked_names}}" \
    "$(list_setting_names | sort)"

  for setting_name in "${(@k)FIXED_SETTINGS}"; do
    # When - loading it, and printing one
    call load_and_run "print -r -- \"\${${setting_name}}\""

    # Then - it's as decided
    expect_equal "${setting_name}" "${FIXED_SETTINGS[${setting_name}]}" \
      "${CALL_OUTPUT}"
  done

  test_case "finds the helper beside it, and keeps the rest in the home folder"

  # When - loading it with a stand-in home
  call load_and_run 'print -rl -- "${HELPER_SOURCE}" "${LOG_DIR}" \
    "${STATE_DIR}" "${TOPIC_FILE}" "${DOMAIN}" "${AGENT_PLIST}" \
    "${BUILD_LOCK_FILE}"'

  # Then - the helper is this repo's, and the others follow the home folder
  expect_equal "paths" "${HELPER_FILE}
${SANDBOX}/home/Library/Logs/pam-duo-macos-updater
${SANDBOX}/home/.local/state/pam-duo-macos-updater
${SANDBOX}/home/.config/pam-duo-macos-updater/ntfy-topic
gui/${EUID}
${SANDBOX}/home/Library/LaunchAgents/io.github.jjloneman.\
pam-duo-macos-updater-check.plist
${SANDBOX}/home/.local/state/pam-duo-macos-updater/lock" "${CALL_OUTPUT}"

  return 0
}

# Tests that no stand-in setting is the same as the real one.
#
# - Some once were, so a module that wrote the value out passed its tests.
test_stand_ins() {
  local print_settings="print -rl --" setting_name
  local -a real_values same_settings setting_names
  local -i setting_index

  setting_names=(${(f)"$(list_setting_names)"})

  describe "test/module_helpers.zsh, standing in for lib/paths.zsh"
  test_case "gives every setting a value that isn't the real one"

  # Given - code that prints every real setting, in order
  for setting_name in "${setting_names[@]}"; do
    print_settings+=" \"\${${setting_name}}\""
  done

  # When - loading them
  call load_and_run "${print_settings}"
  real_values=("${(@f)CALL_OUTPUT}")

  for setting_index in {1..${#setting_names}}; do
    setting_name="${setting_names[setting_index]}"

    # One the modules never read has no stand-in, so it's empty here.
    if [[ ${(P)setting_name-} == "${real_values[setting_index]-}" ]]; then
      same_settings+=("${setting_name}")
    fi
  done

  # Then - each has a real value, and none is the stand-in's
  expect_equal "real values" "${#setting_names}" "${#real_values}"
  expect_equal "same as the real ones" "" "${same_settings[*]}"

  return 0
}

# Tests that the environment and later code can't change a setting.
test_unchangeable() {
  local setting_name
  local -a setting_names

  setting_names=(${(f)"$(list_setting_names)"})

  describe "lib/paths.zsh, against changes from outside"
  test_case "ignores the environment, and makes every setting read-only"

  # Given - settings to check
  expect_contains "names" " PAM_MODULE_PATH " " ${setting_names[*]} "

  for setting_name in "${setting_names[@]}"; do
    # When - loading it with the setting already in the environment
    local -x "${setting_name}=from-outside"
    call load_and_run "print -r -- \"\${${setting_name}}\"
      print -r -- \"\${(t)${setting_name}}\""
    unset "${setting_name}"

    # Then - the outside value is gone, and the setting is read-only
    expect_missing "${setting_name}" "from-outside" "${CALL_OUTPUT}"
    expect_contains "${setting_name}'s type" "readonly" "${CALL_OUTPUT}"
  done

  return 0
}

run_module_tests "paths" \
  test_failed_load \
  test_helper_copies \
  test_module_folder \
  test_settings \
  test_stand_ins \
  test_unchangeable
exit "$?"
