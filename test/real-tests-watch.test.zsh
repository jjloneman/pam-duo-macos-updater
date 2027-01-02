#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the watcher sees each change, and ends when it should.

# Order: the parts load with the stand-in settings that the first two make.
source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${0:A:h}/real_tests_part_helpers.zsh"

# Checks that one line of the watcher's holds a time, then this.
expect_watch_line() {
  local -a lines

  lines=(${(f)"$(read_if_present "${WATCH_FILE}")"})
  expect_equal "line ${1}" "a time, then ${2}" \
    "${lines[${1}]/#<->.<-> /a time, then }"

  return 0
}

# Succeeds once the watcher has rested this many times.
has_rested() {
  local -a rests

  rests=(${(f)"$(read_if_present "${SANDBOX}/rests")"})

  ((${#rests} >= ${1}))

  return "$?"
}

# Succeeds once the watcher has written this many lines.
has_watch_lines() {
  local -a lines

  lines=(${(f)"$(read_if_present "${WATCH_FILE}")"})

  ((${#lines} >= ${1}))

  return "$?"
}

# Stands in for the disk, as the real one may be busy for seconds.
sync() {
  return 0
}

# Tests what the watcher writes, and stopping it.
test_watcher() {
  local first_number second_number watcher

  describe "start_watcher and stop_watcher"
  test_case "note each change once, until told to stop"

  # Given - a module, and lines from an earlier case
  replace_module old
  first_number="$(read_file_number)"
  print -r -- "earlier" > "${WATCH_FILE}"
  call_part clear_watch

  # When - watching while it's replaced, then marked, then left without either
  call_part start_watcher
  watcher="${WATCHER_PID}"
  wait_until has_rested 3
  replace_module new
  second_number="$(read_file_number)"
  wait_until has_watch_lines 2
  : > "${SWAPPED_FLAG}"
  wait_until has_watch_lines 3
  rm -f -- "${SWAPPED_FLAG}" "${PAM_MODULE_PATH}"
  wait_until has_watch_lines 4

  # Then - each is there
  expect_watch_line 1 "${first_number} no"
  expect_watch_line 2 "${second_number} no"
  expect_watch_line 3 "${second_number} yes"

  # When/Then - it's told to stop
  call_part stop_watcher
  expect_equal "stopped" "0" "${CALL_STATUS}"
  expect_equal "forgotten" "" "${WATCHER_PID}"
  call kill -0 "${watcher}"
  expect_equal "gone" "1" "${CALL_STATUS}"

  return 0
}

# Tests when there's no watcher.
test_watcher_absent() {
  describe "start_watcher and stop_watcher, with no watcher"
  test_case "do nothing when there's none to stop, or nowhere to write"

  # When/Then - stopping again is harmless
  call_part stop_watcher
  expect_equal "none" "0" "${CALL_STATUS}"

  # When/Then - a folder is in the way of the file
  rm -f -- "${WATCH_FILE}"
  mkdir -- "${WATCH_FILE}"
  call_part start_watcher
  expect_equal "nowhere" "1" "${CALL_STATUS}"
  expect_equal "nowhere's watcher" "" "${WATCHER_PID}"
  call_part clear_watch
  expect_equal "nowhere to empty" "1" "${CALL_STATUS}"

  return 0
}

# Tests a module that goes back just before the watcher is stopped.
test_watcher_last_look() {
  local last_number

  describe "stop_watcher"
  test_case "sees a change the watcher had no time for"

  # Given - a watcher that has seen the module, after what was there before
  replace_module new
  print -r -- "earlier" > "${WATCH_FILE}"
  call_part start_watcher
  wait_until has_rested 1

  # When - the module is replaced, and the watcher stopped at once
  replace_module old
  last_number="$(read_file_number)"
  call_part stop_watcher

  # Then - the last line has it, and the first is still there
  expect_contains "last look" " ${last_number} no" \
    "$(tail -n 1 "${WATCH_FILE}")"
  expect_equal "first line" "earlier" "$(head -n 1 "${WATCH_FILE}")"

  return 0
}

# Tests that the watcher never outlives the script.
test_watcher_orphaned() {
  local parent

  describe "watch_module"
  test_case "ends once the process it was given is gone"

  # Given - a watcher of a process this test started
  setopt local_options no_bg_nice
  command sleep 60 &
  parent="${!}"
  watch_and_say "${parent}" &
  wait_until has_watch_lines 1
  expect_equal "while it lives" "" "$(print -r -- "${SANDBOX}"/watch-ended(N))"

  # When - that process ends
  kill "${parent}"
  wait "${parent}" 2> /dev/null

  # Then - so does the watcher
  wait_until test -e "${SANDBOX}/watch-ended"

  return 0
}

# Watches for as long as a process lives, and says when that's over.
watch_and_say() {
  watch_module "${1}"
  : > "${SANDBOX}/watch-ended"

  return 0
}

# Waits as the real one does, and notes each of the watcher's own rests.
zselect() {
  if [[ ${2} == "${WATCH_PAUSE_HUNDREDTHS}" ]]; then
    print -r -- rest >> "${SANDBOX}/rests"
  fi

  builtin zselect "$@"

  return "$?"
}

run_module_tests "real tests' watcher" \
  test_watcher \
  test_watcher_absent \
  test_watcher_last_look \
  test_watcher_orphaned
exit "$?"
