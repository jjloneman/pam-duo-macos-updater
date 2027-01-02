#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves an install that never finished is reported, and one that's still
# running isn't taken for it.
#
# - The lock is a real one, held by a second process.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# The process holding the lock, or 0 when there's none.
typeset -gi HOLDER_ID=0

# What looks for the lock.
zmodload zsh/system

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/standing_problems.zsh"

# Runs a function, keeping only what it prints on stderr.
errors_only() {
  "$@" 2>&1 > /dev/null

  return "$?"
}

# Runs a function, keeping only what it prints on stdout.
facts_only() {
  "$@" 2> /dev/null

  return "$?"
}

# Starts another process that takes the lock, and waits until it has.
#
# - It waits with a builtin, so stopping it leaves nothing behind, and it ends
#   by itself after 30 seconds.
hold_lock() {
  local -i checks=0

  : > "${BUILD_LOCK_FILE}"
  /bin/zsh -f -c 'zmodload zsh/system zsh/zselect
    zsystem flock "${1}" && : > "${2}"
    zselect -t 3000' holder "${BUILD_LOCK_FILE}" "${SANDBOX}/held" &
  typeset -gi HOLDER_ID="$!"

  while ((checks < 200)); do
    if [[ -e ${SANDBOX}/held ]]; then
      return 0
    fi

    sleep 0.05
    checks=$((checks + 1))
  done

  return 1
}

# Stops the process holding the lock, and waits until it's gone.
stop_holder() {
  kill "${HOLDER_ID}"
  wait "${HOLDER_ID}" 2> /dev/null
  typeset -gi HOLDER_ID=0

  return 0
}

# Tests an install that's still running.
test_running_install() {
  describe "warn_if_install_unfinished, while another run holds the lock"
  test_case "says it's too soon to tell, and doesn't fail"

  # Given - an install's marker, and a run holding the lock
  : > "${SWAPPED_FLAG}"
  hold_lock
  expect_equal "holder" "0" "$?"

  # When - checking
  call facts_only warn_if_install_unfinished

  # Then - it's only a fact
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "Another run is still working, so it's too soon to say \
whether its install finished." "${CALL_OUTPUT}"

  test_case "warns once that run is gone"

  # Given - the run has ended, leaving its marker
  stop_holder

  # When/Then - that install never finished
  call warn_if_install_unfinished
  expect_equal "later" "1" "${CALL_STATUS}"

  return 0
}

# Tests a marker that no run is behind.
test_unfinished_install() {
  describe "warn_if_install_unfinished"
  test_case "says nothing without a marker"

  # When/Then - there's none
  call warn_if_install_unfinished
  expect_equal "none" "0" "${CALL_STATUS}"
  expect_equal "none's output" "" "${CALL_OUTPUT}"

  test_case "warns on stderr, whatever state the lock's file is in"

  # Given - a marker
  : > "${SWAPPED_FLAG}"

  # When/Then - no run has ever made the lock's file
  call errors_only warn_if_install_unfinished
  expect_equal "no file" "1" "${CALL_STATUS}"
  expect_equal "no file's output" \
    "WARNING: an install didn't finish, so test sudo now" "${CALL_OUTPUT}"

  # When/Then - it's there, and free
  : > "${BUILD_LOCK_FILE}"
  call warn_if_install_unfinished
  expect_equal "free" "1" "${CALL_STATUS}"

  # When/Then - it can't be opened
  chmod 000 "${BUILD_LOCK_FILE}"
  call warn_if_install_unfinished
  expect_equal "unreadable" "1" "${CALL_STATUS}"

  test_case "says nothing if the install finishes as it looks"

  # When/Then - the marker goes, then the lock
  call warn_as_install_finishes
  expect_equal "finished" "0" "${CALL_STATUS}"
  expect_equal "finished's output" "" "${CALL_OUTPUT}"

  return 0
}

# Checks for an unfinished install as a run removes its marker and then frees
# the lock. A subshell keeps the stand-in from the other tests.
warn_as_install_finishes() {
  (
    is_another_run_active() {
      rm -f -- "${SWAPPED_FLAG}"

      return 1
    }

    warn_if_install_unfinished
  )

  return "$?"
}

run_module_tests "unfinished install" \
  test_running_install \
  test_unfinished_install
exit "$?"
