#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the script and its modules decide correctly together, from GitHub's
# release lists to the alert sent, with only the network played.
#
# - Each run is of a copy in the sandbox. The other tests cover each module with
#   the rest played, so this only has what takes several of them.

# The daily job's own name, which its settings file is called.
typeset -gr REAL_AGENT_LABEL="io.github.jjloneman.pam-duo-macos-updater-check"

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/entry_point_helpers.zsh"
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/release_helpers.zsh"
source "${0:A:h}/replace_line_helpers.zsh"
source "${0:A:h}/whole_script_helpers.zsh"

# Causes one of the problems `auto` and `status` report.
make_problem() {
  if ((${#} != 2)); then
    print -r -- "make_problem needs a problem and the state folder" >&2

    return 2
  fi

  case "${1}" in
    failed-check)
      : > "${2}/last-check-failure"
      ;;
    failed-run)
      print -r -- $'\tlast exit code = 127' > "${SANDBOX}/job-state"
      ;;
    helper)
      rm -f -- "${HELPER_PATH}"
      ;;
    module)
      rm -f -- "${PAM_MODULE_PATH}"
      mkdir -p -- "${SANDBOX}/home/Library/LaunchAgents"
      : > "${SANDBOX}/home/Library/LaunchAgents/${REAL_AGENT_LABEL}.plist"
      ;;
    release)
      offer_releases openssl-3.5.8@80
      ;;
    unfinished)
      : > "${SWAPPED_FLAG}"
      ;;
    *)
      print -r -- "make_problem doesn't know ${1}" >&2

      return 2
      ;;
  esac

  return "$?"
}

# Tests a build of a release still held back, up to its first real step.
test_build() {
  local state_dir="${SANDBOX}/home/.local/state/pam-duo-macos-updater"

  describe "pam-duo-macos-updater build"
  test_case "takes a held release when told to, and cleans up when it fails"

  # Given - a day-old release, whose tarballs match but aren't tarballs
  prepare_script
  offer_releases openssl-3.5.9@40 openssl-3.5.10@1

  # When - building it
  run_whole_script build --ignore-moratorium

  # Then - it gets as far as unpacking, and leaves no build folder
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "target" "OpenSSL 3.5.9 -> 3.5.10" "${CALL_OUTPUT}"
  expect_contains "reason" "build step failed" "${CALL_OUTPUT}"
  expect_equal "build folder" "" "$(print -r -- "${state_dir}"/build.*(N))"

  return 0
}

# Tests what the daily check sends.
test_check() {
  local home="${SANDBOX}/home"

  describe "pam-duo-macos-updater check"
  test_case "says nothing when the module is current"

  # Given - only the installed releases
  prepare_script
  offer_releases openssl-3.5.9@40

  # When/Then - it sends nothing, and records that it worked
  run_whole_script check
  expect_sent ""
  expect_contains "last success" "last-check-success" \
    "$(print -r -- "${home}"/.local/state/pam-duo-macos-updater/*(N:t))"

  test_case "never offers an older release than the one installed"

  # Given - an installed release too new to be allowed yet
  prepare_script
  offer_releases openssl-3.5.8@80 openssl-3.5.9@1

  # When/Then - it sends nothing
  run_whole_script check
  expect_sent ""

  return 0
}

# Tests that a check that can't tell never looks like good news.
test_failed_check() {
  local release_text

  describe "pam-duo-macos-updater check, when it can't tell"
  test_case "alerts and fails for an answer that isn't a list of releases"

  for release_text in "not json" '{"message":"rate limit exceeded"}' "[]"; do
    # Given - that answer
    prepare_script
    print -r -- "${release_text}" > "${SANDBOX}/openssl.json"

    # When/Then - it fails, and says so
    run_whole_script check
    expect_equal "status for ${release_text}" "1" "${CALL_STATUS}"
    expect_equal "sent for ${release_text}" "Daily check failed: couldn't \
read OpenSSL's releases from GitHub" "$(read_if_present "${SANDBOX}/sent")"
  done

  test_case "alerts and fails when the module is missing"

  # Given - none
  prepare_script
  rm -f -- "${PAM_MODULE_PATH}"

  # When/Then - it fails, and says so
  run_whole_script check
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "sent" "Daily check failed: ${PAM_MODULE_PATH} is missing, so \
Duo can't be approving sudo" "$(read_if_present "${SANDBOX}/sent")"

  return 0
}

# Tests `auto` and `status` when all is well.
test_healthy() {
  local command

  describe "pam-duo-macos-updater auto and status"
  test_case "succeed when nothing is wrong"

  # Given - a check that worked
  prepare_script
  run_whole_script check

  for command in auto status; do
    # When/Then - there's nothing to warn about
    run_whole_script "${command}"
    expect_equal "${command}" "0" "${CALL_STATUS}"
    expect_missing "${command}'s output" "WARNING" "${CALL_OUTPUT}"
  done

  return 0
}

# Tests a helper that isn't the one this repo holds.
test_helper_problem() {
  describe "pam-duo-macos-updater check, with a missing helper"
  test_case "says how to install it"

  # Given - no helper
  prepare_script
  offer_releases openssl-3.5.9@40
  rm -f -- "${HELPER_PATH}"

  # When/Then - the alert names the command
  run_whole_script check
  expect_sent "${HELPER_PATH} is missing: run pam-duo-macos-updater \
install-helper"

  return 0
}

# Tests what it sends when a release is ready.
test_ready_update() {
  describe "pam-duo-macos-updater check, with an update ready"
  test_case "offers a release once it's old enough, and only once"

  # Given - 3.5.10, which is newer than 3.5.9 though it sorts before it as text
  prepare_script
  offer_releases openssl-3.5.9@40 openssl-3.5.10@8

  # When/Then - it sends one alert over two runs
  run_whole_script check
  run_whole_script check
  expect_sent "Ready: OpenSSL 3.5.9 -> 3.5.10, duo_unix 2.3.0 -> 2.3.0. Run \
update; approve 2 pushes."

  test_case "offers a release of Duo's alone"

  # Given - no newer OpenSSL
  prepare_script
  offer_releases openssl-3.5.9@40 duo_unix-2.3.1@20

  # When/Then - it says which changed
  run_whole_script check
  expect_sent "Ready: OpenSSL 3.5.9 -> 3.5.9, duo_unix 2.3.0 -> 2.3.1. Run \
update; approve 2 pushes."

  return 0
}

# Tests that `auto` and `status` agree about what's already wrong.
test_standing_problems() {
  local command problem
  local state_dir="${SANDBOX}/home/.local/state/pam-duo-macos-updater"

  # What each problem makes both commands say.
  local -A problem_texts=(
    failed-check "the last daily Duo check failed"
    failed-run "the last daily Duo check failed"
    helper "${SANDBOX}/libexec/pam-duo-macos-updater-root is missing"
    module "${PAM_MODULE_PATH} is missing"
    release "no longer listed, so it may have been pulled: OpenSSL 3.5.9"
    unfinished "an install didn't finish"
  )

  describe "pam-duo-macos-updater auto and status, with a problem"
  test_case "both fail, and say what it is"

  for problem in "${(@k)problem_texts}"; do
    # Given - a check that worked, then that problem
    prepare_script
    run_whole_script check
    make_problem "${problem}" "${state_dir}"

    for command in auto status; do
      # When/Then - both count it
      run_whole_script "${command}"
      expect_equal "${command}, ${problem}" "1" "${CALL_STATUS}"
      expect_contains "${command}, ${problem}'s output" \
        "${problem_texts[${problem}]}" "${CALL_OUTPUT}"
    done

    rm -f -- "${SWAPPED_FLAG}"
  done

  return 0
}

run_module_tests "whole script" \
  test_build \
  test_check \
  test_failed_check \
  test_healthy \
  test_helper_problem \
  test_ready_update \
  test_standing_problems
exit "$?"
