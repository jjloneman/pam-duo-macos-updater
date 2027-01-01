#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves only one run at a time holds the script's lock, and what a run that
# has to wait for it says and does.
#
# - Each run is of a copy whose `status` or `check` is replaced by a scenario.

typeset -gr REPO_ROOT="${0:A:h:h}"

# What the second run does: it waits a second for the lock, and says if it got
# it.
typeset -gr SECOND_RUN='run_daily_check() {
  if take_lock 1; then
    print -r -- "second got it"
  else
    return 1
  fi
}'

source "${0:A:h}/entry_point_helpers.zsh"
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"

# Tests a call that can't do anything.
test_arguments() {
  local copy="${SANDBOX}/copy"

  describe "take_lock, with no limit"
  test_case "needs to know how long to wait"

  # Given - a run that doesn't say
  make_stub_copy "${copy}" 'run_daily_check() { take_lock }'

  # When/Then - it fails, and says so
  call run_script "${copy}/bin/pam-duo-macos-updater" check
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "take_lock needs" "${CALL_OUTPUT}"

  return 0
}

# Tests that a run stops waiting after its limit.
test_held_lock() {
  local copy="${SANDBOX}/copy"
  local script="${copy}/bin/pam-duo-macos-updater"

  describe "take_lock, when another run keeps it"
  test_case "says it's waiting, then gives up after the limit"

  # Given - a run that starts another while it holds the lock
  make_stub_copy "${copy}" "${SECOND_RUN}"'
  show_status() {
    if take_lock 1; then
      print -r -- "first got it"
    fi

    /bin/zsh -f "${SCRIPT_PATH}" check
    print -r -- "second ended with $?"
  }'

  # When - running it
  call run_script "${script}" status

  # Then - only the first got it, and the second says why it stopped
  expect_contains "first" "first got it" "${CALL_OUTPUT}"
  expect_contains "waiting" \
    " waiting up to 1 seconds for another run to finish" "${CALL_OUTPUT}"
  expect_contains "reason" \
    "pam-duo-macos-updater: another run still holds the lock
second ended with 1" "${CALL_OUTPUT}"
  expect_missing "second" "second got it" "${CALL_OUTPUT}"

  # When/Then - with the first gone, another run gets it without waiting
  call run_script "${script}" check
  expect_equal "later" "second got it" "${CALL_OUTPUT}"

  return 0
}

# Tests a lock that can't be made or taken.
test_lock_file() {
  local copy="${SANDBOX}/copy"
  local state_dir="${SANDBOX}/home/.local/state/pam-duo-macos-updater"

  describe "take_lock, with a file it can't use"
  test_case "says when it can't make the lock's file"

  # Given - a state folder nothing can be added to
  make_stub_copy "${copy}" "${SECOND_RUN}"
  mkdir -p "${state_dir}" "${SANDBOX}/home/Library/Logs/pam-duo-macos-updater"
  chmod 555 "${state_dir}"

  # When/Then - it fails, naming the file
  call run_script "${copy}/bin/pam-duo-macos-updater" check
  chmod 755 "${state_dir}"
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "couldn't create the lock file ${state_dir}/lock" \
    "${CALL_OUTPUT}"

  test_case "doesn't blame another run for a file it can't open"

  # Given - a folder where the file should be
  mkdir -- "${state_dir}/lock"

  # When/Then - it fails, naming the file
  call run_script "${copy}/bin/pam-duo-macos-updater" check
  expect_equal "folder's status" "1" "${CALL_STATUS}"
  expect_contains "folder's message" \
    "couldn't take the lock ${state_dir}/lock" "${CALL_OUTPUT}"
  expect_missing "folder's blame" "another run" "${CALL_OUTPUT}"

  return 0
}

# Tests that a waiting run goes on once the lock is free.
test_released_lock() {
  local copy="${SANDBOX}/copy"
  local second_output="${SANDBOX}/home/second"

  describe "take_lock, when the other run ends"
  test_case "takes its turn"

  # Given - a run that holds the lock until another is waiting for it
  make_stub_copy "${copy}" "${SECOND_RUN/take_lock 1/take_lock 30}"'
  show_status() {
    local -i checks=0
    take_lock 1
    /bin/zsh -f "${SCRIPT_PATH}" check > "${HOME}/second" 2>&1 &

    while ((checks < 200)); do
      if grep -qs " waiting up to 30" "${HOME}/second"; then
        print -r -- "second is waiting"
        break
      fi

      sleep 0.05
      checks=$((checks + 1))
    done
  }'

  # When - running it, and waiting for the second to end
  call run_script "${copy}/bin/pam-duo-macos-updater" status
  wait_for_text "second got it" "${second_output}"

  # Then - it waited, then got the lock
  expect_equal "first" "second is waiting" "${CALL_OUTPUT}"
  expect_contains "second" "second got it" \
    "$(read_if_present "${second_output}")"

  return 0
}

# Waits for a file to hold some text, for up to about 10 seconds.
wait_for_text() {
  local -i checks=0

  while ((checks < 200)); do
    if grep -qsF "${1}" "${2}"; then
      return 0
    fi

    sleep 0.05
    checks=$((checks + 1))
  done

  return 1
}

run_module_tests "lock" \
  test_arguments \
  test_held_lock \
  test_lock_file \
  test_released_lock
exit "$?"
