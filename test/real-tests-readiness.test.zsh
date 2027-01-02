#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves that no case starts unless its result could be trusted and undone.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# What the stand-in ps lists, and the hour the stand-in clock shows.
typeset -g FAKE_HOUR="" PS_OUTPUT=""

# Stands in for the person, who says yes unless the test named `yes`.
ask_yes() {
  record_call "${1}"
  succeeds yes

  return "$?"
}

# Stands in for `lib/helper.zsh`.
is_helper_current() {
  succeeds is_helper_current

  return "$?"
}

# Makes everything an install needs, and nothing that would stop one.
make_ready() {
  typeset -g CONFIRM_TIMEOUT="" PS_OUTPUT="/sbin/launchd"
  typeset -ga FAILING=()
  print -r -- "typeset -gri CONFIRM_TIMEOUT_SECONDS=180" > "${HELPER_PATH}"
  : > "${SPARE_MODULE_PATH}"
  rm -f -- "${SETTING_NOTE}" "${RESTART_FILE}" "${SWAPPED_FLAG}"

  return 0
}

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

# Stands in for the clock, which shows FAKE_HOUR.
strftime() {
  if [[ ${1} != %-H ]]; then
    refuse_real_tool strftime

    return "$?"
  fi

  print -r -- "${FAKE_HOUR}"

  return 0
}

# Tests asking whether the sudo setting is gone.
test_ask_setting_removed() {
  describe "ask_setting_removed"
  test_case "keeps its note until the person says it's gone"

  # Given - the note, and a no
  : > "${SETTING_NOTE}"
  typeset -ga FAILING=(yes)

  # When/Then - it fails, and the next run will ask again
  call_part ask_setting_removed
  expect_equal "no's status" "1" "${CALL_STATUS}"
  expect_contains "no's message" "remove ${SUDOERS_FILE}" "${last_error}"
  expect_equal "no's note" "${SETTING_NOTE}" \
    "$(print -r -- "${SETTING_NOTE}"(N))"

  # When/Then - a yes forgets it
  typeset -ga FAILING=()
  call_part ask_setting_removed
  expect_equal "yes's status" "0" "${CALL_STATUS}"
  expect_contains "yes's output" "rm -f ${SUDOERS_FILE}" "${CALL_OUTPUT}"
  expect_equal "yes's note" "" "$(print -r -- "${SETTING_NOTE}"(N))"

  return 0
}

# Tests the warning about the daily check, which runs at 6 in the tests.
test_check_due() {
  local hour
  local -A wanted_by_hour=(0 quiet 4 quiet 5 warns 6 warns 7 quiet 23 quiet)

  describe "warn_if_check_due"
  test_case "warns in the check's own hour and the one before"

  for hour in "${(@k)wanted_by_hour}"; do
    # When - the clock shows that hour
    typeset -g FAKE_HOUR="${hour}"
    call_part warn_if_check_due

    # Then - it never fails, and only warns when it should
    expect_equal "${hour}'s status" "0" "${CALL_STATUS}"

    if [[ ${wanted_by_hour[${hour}]} == warns ]]; then
      expect_contains "${hour}" "the daily check runs at 6:00" "${CALL_OUTPUT}"
    else
      expect_equal "${hour}" "" "${CALL_OUTPUT}"
    fi
  done

  return 0
}

# Tests a Mac where an install could start.
test_install_ready() {
  describe "check_install_ready"
  test_case "succeeds when all is there, with the helper's limit read"

  # Given - everything
  make_ready

  # When/Then - it asks nothing
  call_part check_install_ready
  expect_equal "ready" "0" "${CALL_STATUS}"
  expect_equal "ready's output" "" "${CALL_OUTPUT}"
  expect_equal "limit" "180" "${CONFIRM_TIMEOUT}"
  expect_equal "questions" "" "$(read_calls)"

  return 0
}

# Tests each thing that stops an install from starting.
test_install_ready_refusals() {
  describe "check_install_ready, with one thing wrong"
  test_case "refuses for any one thing"

  # When/Then - the helper isn't the repo's
  make_ready
  typeset -ga FAILING=(is_helper_current)
  call_part check_install_ready
  expect_equal "helper" "1" "${CALL_STATUS}"

  # When/Then - its limit can't be read
  make_ready
  : > "${HELPER_PATH}"
  call_part check_install_ready
  expect_equal "limit's status" "1" "${CALL_STATUS}"

  # When/Then - there's no spare module
  make_ready
  rm -f -- "${SPARE_MODULE_PATH}"
  call_part check_install_ready
  expect_equal "spare" "1" "${CALL_STATUS}"
  expect_contains "spare's message" "${SPARE_MODULE_PATH} is missing" \
    "${last_error}"

  # When/Then - a helper is still running
  make_ready
  typeset -g PS_OUTPUT="/bin/zsh -f ${HELPER_PATH} module checksum id"
  call_part check_install_ready
  expect_equal "running" "1" "${CALL_STATUS}"
  expect_contains "running's message" "still waiting" "${last_error}"

  return 0
}

# Tests a sudo setting that an earlier run may have left on.
test_install_ready_setting() {
  describe "check_install_ready, after a run that had the setting added"
  test_case "goes by what the person says of it"

  # Given - its note
  make_ready
  : > "${SETTING_NOTE}"

  # When/Then - it's still on
  typeset -ga FAILING=(yes)
  call_part check_install_ready
  expect_equal "still on" "1" "${CALL_STATUS}"

  # When/Then - it's gone
  typeset -ga FAILING=()
  call_part check_install_ready
  expect_equal "gone" "0" "${CALL_STATUS}"
  expect_equal "questions" "Is it gone?
Is it gone?" "$(read_calls)"

  return 0
}

# Tests what an install can leave.
test_leftovers() {
  describe "list_leftovers"
  test_case "names each thing left, or none"

  # When/Then - nothing, then one more each time
  call_part list_leftovers
  expect_equal "nothing" "none" "${CALL_OUTPUT}"
  : > "${SWAPPED_FLAG}"
  call_part list_leftovers
  expect_equal "mark" "mark" "${CALL_OUTPUT}"
  : > "${CONFIRMED_FLAG}"
  call_part list_leftovers
  expect_equal "two" "proof, mark" "${CALL_OUTPUT}"
  : > "${PAM_MODULE_PATH}.new"
  call_part list_leftovers
  expect_equal "all" "proof, staged module, mark" "${CALL_OUTPUT}"

  # When/Then - the middle one alone
  rm -f -- "${CONFIRMED_FLAG}" "${SWAPPED_FLAG}"
  call_part list_leftovers
  expect_equal "staged module" "staged module" "${CALL_OUTPUT}"

  return 0
}

# Tests what stops every case, and what stops only those that install.
test_ready() {
  describe "check_ready and check_nothing_left"
  test_case "let a build start without a helper, or a way back"

  # Given - only the helper is wrong
  make_ready
  typeset -ga FAILING=(is_helper_current)

  # When/Then - only the build may start
  call_part check_ready build
  expect_equal "build" "0" "${CALL_STATUS}"
  call_part check_ready approve
  expect_equal "approve" "1" "${CALL_STATUS}"
  make_ready
  call_part check_ready approve
  expect_equal "approve, once ready" "0" "${CALL_STATUS}"

  test_case "refuse every case while something is left"

  # When/Then - a mark is there
  : > "${SWAPPED_FLAG}"
  call_part check_ready build
  expect_equal "mark" "1" "${CALL_STATUS}"
  expect_contains "mark's message" "left something behind (mark)" \
    "${last_error}"

  # When/Then - a restart isn't finished, which comes first
  : > "${RESTART_FILE}"
  call_part check_ready build
  expect_equal "restart" "1" "${CALL_STATUS}"
  expect_contains "restart's message" "after-restart" "${last_error}"

  return 0
}

# Tests an install that still waits, which has the same files as a leftover.
test_ready_waiting() {
  describe "check_ready, while an install is waiting"
  test_case "says to wait, not to undo it"

  # Given - its helper and its mark
  make_ready
  typeset -g PS_OUTPUT="/bin/zsh -f ${HELPER_PATH} module checksum id"
  : > "${SWAPPED_FLAG}"

  # When/Then - even a build has to wait
  call_part check_ready build
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "message" "still waiting" "${last_error}"
  expect_missing "advice" "Put the old module back" "${last_error}"

  return 0
}

run_module_tests "real tests' readiness" \
  test_ask_setting_removed \
  test_check_due \
  test_install_ready \
  test_install_ready_refusals \
  test_install_ready_setting \
  test_leftovers \
  test_ready \
  test_ready_waiting
exit "$?"
