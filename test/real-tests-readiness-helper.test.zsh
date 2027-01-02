#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves what's read of the helper: how long it waits, and whether it's running.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# What the stand-in ps lists.
typeset -g PS_OUTPUT=""

# The helper itself, which is only read here.
typeset -gr REAL_HELPER="${REPO_ROOT}/libexec/pam-duo-macos-updater-root"

# Stands in for ps, and refuses any other question than the one expected.
ps() {
  if [[ "$*" != "-axww -o command=" ]]; then
    refuse_real_tool ps

    return "$?"
  fi

  print -r -- "${PS_OUTPUT}"
  succeeds ps

  return "$?"
}

# Tests reading how long the helper waits.
test_confirm_timeout() {
  local limit_line="typeset -gri CONFIRM_TIMEOUT_SECONDS=45"
  local wrong_text

  describe "read_confirm_timeout"
  test_case "reads the one line that sets it"

  # Given - that line, among others
  print -rl -- "#!/bin/zsh -f" "${limit_line}" "typeset -gri OTHER=7" \
    > "${HELPER_PATH}"

  # When/Then - it's set
  call_part read_confirm_timeout
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "limit" "45" "${CONFIRM_TIMEOUT}"

  test_case "refuses anything else, and keeps what it had"

  for wrong_text in "" "typeset -gri OTHER=7" "# ${limit_line}" \
    "${limit_line}"$'\n'"${limit_line}" "${limit_line}0000" "${limit_line}s"; do
    # Given - a helper that can't be read for sure
    print -r -- "${wrong_text}" > "${HELPER_PATH}"

    # When/Then - it's refused
    call_part read_confirm_timeout
    expect_equal "${wrong_text:-empty}" "1" "${CALL_STATUS}"
    expect_equal "${wrong_text:-empty}'s limit" "45" "${CONFIRM_TIMEOUT}"
  done

  # When/Then - there's no helper
  rm -f -- "${HELPER_PATH}"
  call_part read_confirm_timeout
  expect_equal "no helper" "1" "${CALL_STATUS}"

  return 0
}

# Tests that the helper's own line still looks the way the script expects.
test_confirm_timeout_real() {
  describe "read_confirm_timeout, on this repo's helper"
  test_case "reads the real helper"

  # When/Then - there's exactly one such line
  typeset -g HELPER_PATH="${REAL_HELPER}"
  call_part read_confirm_timeout
  expect_equal "real helper" "0" "${CALL_STATUS}"

  return 0
}

# Tests looking for the helper among everything that's running.
test_helper_running() {
  describe "is_helper_running"
  test_case "finds the helper by its arguments"

  # When/Then - it's there
  typeset -g PS_OUTPUT="/sbin/launchd
/bin/zsh -f ${HELPER_PATH} /a/module.so checksum id
/usr/sbin/cron"
  call_part is_helper_running
  expect_equal "running" "0" "${CALL_STATUS}"

  # When/Then - only an editor has it open
  typeset -g PS_OUTPUT="/sbin/launchd
vim ${HELPER_PATH}
/usr/sbin/cron"
  call_part is_helper_running
  expect_equal "editor" "1" "${CALL_STATUS}"

  test_case "counts a ps that failed as running"

  # Given - a ps that printed something first
  typeset -ga FAILING=(ps)

  # When/Then - nothing may start
  call_part is_helper_running
  expect_equal "failed ps" "0" "${CALL_STATUS}"

  return 0
}

run_module_tests "real tests' view of the helper" \
  test_confirm_timeout \
  test_confirm_timeout_real \
  test_helper_running
exit "$?"
