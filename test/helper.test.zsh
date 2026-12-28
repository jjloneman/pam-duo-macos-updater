#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves a helper that isn't safe, or isn't this repo's, is caught, and that
# installing one takes a person at a terminal.
#
# - The stand-in sudo copies files as this user, so the owner and mode checked
#   are this user's.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/helper.zsh"
source "${LIB_DIR}/logging.zsh"

# Stands in for `lib/terminal.zsh`.
is_terminal_attached() {
  succeeds is_terminal_attached

  return "$?"
}

# Sets a helper that's in place and matches the repo's copy.
place_helper() {
  local owner

  mkdir -- "${HELPER_PATH:h}"
  print -r -- "the helper" > "${HELPER_SOURCE}"
  cp -- "${HELPER_SOURCE}" "${HELPER_PATH}"
  chmod 755 "${HELPER_PATH}" "${HELPER_PATH:h}"
  owner="$(id -un)"
  typeset -g HELPER_OWNER_MODE="${owner}:755"

  return 0
}

# Stands in for sudo, doing what `install` would without the owner and group.
#
# - It leaves the file alone when a test names `copy` as failing.
sudo() {
  record_call "sudo $*"

  if [[ ${2} == -d ]]; then
    succeeds folder

    return "$?"
  fi

  if ! succeeds install; then
    return 1
  fi

  if succeeds copy; then
    cp -- "${@[-2]}" "${@[-1]}"
  fi

  return 0
}

# Tests the check on the helper in place.
test_current() {
  describe "is_helper_current"
  test_case "accepts a safe helper that matches"

  # Given - one that does
  place_helper

  # When/Then - it's accepted, with nothing said
  call is_helper_current
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "" "${CALL_OUTPUT}"

  test_case "refuses one that differs"

  # Given - a change in the repo
  print -r -- "changed" > "${HELPER_SOURCE}"

  # When/Then - it's refused, saying what to run
  call is_helper_current
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "${HELPER_PATH} differs from the repo: run \
pam-duo-macos-updater install-helper" "${last_error}"

  return 0
}

# Tests an install that works, or isn't needed.
test_install() {
  describe "install_helper"
  test_case "does nothing when the helper is current"

  # Given - one that is
  place_helper

  # When/Then - it says so, with no sudo
  call install_helper
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "output" "${HELPER_PATH} is already current." "${CALL_OUTPUT}"
  expect_equal "calls" "" "$(read_calls)"

  test_case "shows the change, then installs it as root"

  # Given - a change in the repo
  print -r -- "the new helper" > "${HELPER_SOURCE}"

  # When - installing it
  call install_helper

  # Then - the change is shown before the approval, and the copy matches
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_contains "output" "-the helper
+the new helper
Approve this Duo push to install the helper as root:
Installed ${HELPER_PATH}." "${CALL_OUTPUT}"
  expect_equal "calls" "sudo install -d -o root -g wheel -m 755 ${HELPER_PATH:h}
sudo install -S -o root -g wheel -m 755 ${HELPER_SOURCE} ${HELPER_PATH}" \
    "$(read_calls)"
  expect_same_file "helper" "${HELPER_SOURCE}" "${HELPER_PATH}"

  return 0
}

# Tests what stops an install, by the stand-in that fails.
test_install_failures() {
  local failing_step
  local -A reasons=(
    copy "${HELPER_PATH} differs from the repo"
    folder "couldn't create ${HELPER_PATH:h}"
    install "couldn't install ${HELPER_PATH}"
    is_terminal_attached "installing needs a terminal"
  )

  describe "install_helper, when it fails"
  test_case "says why, for each step"

  # Given - a change to install
  place_helper
  print -r -- "changed" > "${HELPER_SOURCE}"

  for failing_step in "${(@ko)reasons}"; do
    # When - installing it with one step failing
    typeset -ga FAILING=("${failing_step}")
    call install_helper

    # Then - it fails, and never says it's installed
    expect_equal "${failing_step}" "1" "${CALL_STATUS}"
    expect_contains "${failing_step}'s reason" "${reasons[${failing_step}]}" \
      "${last_error}"
    expect_missing "${failing_step}'s output" "Installed" "${CALL_OUTPUT}"
  done

  return 0
}

# Tests a repo with no helper in it.
test_missing_source() {
  describe "install_helper, with nothing to install"
  test_case "refuses when the repo's copy is missing"

  # When/Then - installing fails before any sudo
  call install_helper
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "${HELPER_SOURCE} is missing" "${last_error}"
  expect_equal "calls" "" "$(read_calls)"

  return 0
}

# Tests a helper that others could change, or that isn't there.
test_unsafe() {
  describe "is_helper_current, with an unsafe helper"
  test_case "refuses one others can write, or in a folder they can"

  # Given - one that matches
  place_helper

  # When/Then - the file is refused
  chmod 775 "${HELPER_PATH}"
  call is_helper_current
  expect_contains "file" "must be owned by root, mode 755" "${last_error}"

  # When/Then - its folder is too
  chmod 755 "${HELPER_PATH}"
  chmod 775 "${HELPER_PATH:h}"
  call is_helper_current
  expect_contains "folder" "must be owned by root, mode 755" "${last_error}"

  test_case "refuses a missing one"

  # Given - no helper
  rm -f -- "${HELPER_PATH}"

  # When/Then - it's refused
  call is_helper_current
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "reason" "${HELPER_PATH} is missing" "${last_error}"

  return 0
}

run_module_tests "helper" \
  test_current \
  test_install \
  test_install_failures \
  test_missing_source \
  test_unsafe
exit "$?"
