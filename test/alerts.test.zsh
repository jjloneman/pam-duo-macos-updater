#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves alerts are sent, repeated only when due, and never lost in silence.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# What the stand-in curl returns.
typeset -gi CURL_STATUS=0

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/alerts.zsh"
source "${LIB_DIR}/logging.zsh"

# Stands in for curl, recording each argument on a line of its own.
curl() {
  print -rl -- "$@" >> "${SANDBOX}/curl.log"

  return "${CURL_STATUS}"
}

# Stands in for the clock, leaving every other use of date alone.
date() {
  if [[ ${1} == +%s ]]; then
    print -r -- "${FAKE_NOW}"

    return 0
  fi

  command date "$@"

  return "$?"
}

# Tests an alert that can't be sent, or can't be recorded.
test_failed_alert() {
  describe "alert, when it fails"
  test_case "says which topic file is missing"

  # When - alerting with no topic
  call alert disk-full "The disk is full" 100

  # Then - it fails, naming the file, and records nothing
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "can't send alert: ${TOPIC_FILE} is missing" \
    "${last_error}"
  expect_equal "marker" "" "$(read_if_present "${STATE_DIR}/alerted-disk-full")"

  test_case "keeps the old marker when the send fails"

  # Given - an alert that's due again, and a server that can't be reached
  print -r -- "my-topic" > "${TOPIC_FILE}"
  print -r -- "5" > "${STATE_DIR}/alerted-disk-full"
  typeset -gi CURL_STATUS=22

  # When - alerting
  call alert disk-full "The disk is full" 100

  # Then - it fails, and the next run tries again
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_equal "reason" "can't send alert through ntfy: The disk is full" \
    "${last_error}"
  expect_equal "marker" "5" "$(< "${STATE_DIR}/alerted-disk-full")"

  return 0
}

# Tests an alert for a problem that hasn't gone away.
test_repeated_alert() {
  describe "alert, for a problem still standing"
  test_case "only logs a problem that alerted recently"

  # Given - a topic, and an alert one second short of the interval
  print -r -- "my-topic" > "${TOPIC_FILE}"
  typeset -gi CURL_STATUS=0
  print -r -- "$((FAKE_NOW - 99))" > "${STATE_DIR}/alerted-disk-full"

  # When - alerting again
  call alert disk-full "The disk is still full" 100

  # Then - nothing is sent, and the log still shows it
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "request" "" "$(read_if_present "${SANDBOX}/curl.log")"
  expect_contains "log" "The disk is still full" "${CALL_OUTPUT}"

  test_case "sends again once the interval has passed"

  # Given - an alert exactly one interval ago
  print -r -- "$((FAKE_NOW - 100))" > "${STATE_DIR}/alerted-disk-full"

  # When - alerting again
  call alert disk-full "The disk is still full" 100

  # Then - it's sent, and the marker moves on
  expect_contains "request" "The disk is still full" \
    "$(read_if_present "${SANDBOX}/curl.log")"
  expect_equal "marker" "${FAKE_NOW}" "$(< "${STATE_DIR}/alerted-disk-full")"

  return 0
}

# Tests when an alert is sent, and what it sends.
test_sent_alert() {
  describe "alert"
  test_case "sends a new problem, and records when"

  # Given - a topic, and a server that answers
  typeset -gi CURL_STATUS=0
  print -r -- "my-topic" > "${TOPIC_FILE}"

  # When - alerting for the first time
  call alert disk-full "The disk is full" 100

  # Then - the message goes to the topic, with -f so an HTTP error is a failure,
  # and the marker holds the time
  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "request" "-fsS
--retry
2
--max-time
11
-H
Title: Duo sudo module
-d
The disk is full
https://ntfy.test/my-topic" "$(< "${SANDBOX}/curl.log")"
  expect_equal "marker" "${FAKE_NOW}" "$(< "${STATE_DIR}/alerted-disk-full")"

  # And - it's logged
  expect_contains "log" "alert disk-full: The disk is full" "${CALL_OUTPUT}"

  return 0
}

# Tests an alert that was sent, but whose time can't be kept.
test_unrecorded_alert() {
  describe "alert, when it can't be recorded"
  test_case "fails when the send can't be recorded"

  # Given - a topic, a server that answers, and no state folder to write to
  print -r -- "my-topic" > "${TOPIC_FILE}"
  typeset -gi CURL_STATUS=0
  rm -rf -- "${STATE_DIR:?}"

  # When - alerting
  call alert disk-full "The disk is full" 100

  # Then - the alert went out, but the call still fails
  expect_equal "status" "1" "${CALL_STATUS}"
  expect_contains "sent" "The disk is full" "$(< "${SANDBOX}/curl.log")"

  test_case "refuses to run without its arguments"

  # When/Then - calling it with none
  expect_needs_arguments alert

  return 0
}

run_module_tests "alerts" \
  test_failed_alert \
  test_repeated_alert \
  test_sent_alert \
  test_unrecorded_alert
exit "$?"
