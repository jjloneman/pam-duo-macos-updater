# What the tests of `scripts/real-tests.zsh` share: a sandbox copy of it, run
# on a terminal of its own, with someone to answer it.
#
# - Set REPO_ROOT before this. It also needs test/module_helpers.zsh,
#   test/real_tests_stand_in_helpers.zsh, test/replace_line_helpers.zsh,
#   test/root_helper_helpers.zsh and test/tool_helpers.zsh.
#
# - The copy runs the real lib/install.zsh and a sandbox copy of the real
#   helper, so a message or a file either one changes fails here. Only sudo, the
#   build and the boot's ID are played.

# Read the time without starting a program.
zmodload zsh/datetime

# Run the script on a terminal of its own.
zmodload zsh/zpty

# Whether the script stopped answering as expected, so nothing waits for it.
typeset -gi IS_SCRIPT_LOST=0

# How long to wait for the script to print or do something, in seconds.
typeset -gri PROMPT_TIMEOUT_SECONDS=60

# What the script printed, whole, and the part no wait has matched yet.
typeset -g TERMINAL_TEXT="" UNREAD_TEXT=""

# Keeps what the script printed.
add_output() {
  typeset -g TERMINAL_TEXT="${TERMINAL_TEXT}${1}"
  typeset -g UNREAD_TEXT="${UNREAD_TEXT}${1}"

  return 0
}

# Answers what's asked after an install: how many pushes came, and that sudo
# works.
answer_after_install() {
  answer_line "How many pushes did the install send?" "${1}"
  answer_line "Did it print" y

  return "$?"
}

# Waits until the script prints some text, then types a line.
answer_line() {
  if ! await_text "${1}"; then
    return 1
  fi

  zpty -w -n real_tests "${2}"$'\n'

  return 0
}

# Says that the root shell is open.
answer_root_shell() {
  answer_line "Is a root shell open" y

  return "$?"
}

# Waits until a file holds some text, and fails a check if it never does.
await_file_text() {
  local wanted="${2}"
  local -F deadline=$((EPOCHREALTIME + PROMPT_TIMEOUT_SECONDS))

  while ((IS_SCRIPT_LOST == 0 && EPOCHREALTIME < deadline)); do
    if [[ "$(read_if_present "${1}")" == *"${wanted}"* ]]; then
      return 0
    fi

    command sleep 0.05
  done

  typeset -gi IS_SCRIPT_LOST=1
  fail_check "file" "${1:t} never held: ${wanted}, in: ${TERMINAL_TEXT}"

  return 1
}

# Waits until the install asks for its second push, and the script has seen the
# swap.
await_second_push() {
  local module_number

  if ! await_file_text "${SANDBOX}/sudo-calls" "sudo -A"; then
    return 1
  fi

  module_number="$(stat -f %i "${PAM_MODULE_PATH}")"
  await_file_text "${RECORDS_DIR}/watch" " ${module_number} yes"

  return "$?"
}

# Waits until the script prints some text, and fails a check if it never does.
await_text() {
  local wanted="${1}"
  local -i has_ended=0
  local -F deadline=$((EPOCHREALTIME + PROMPT_TIMEOUT_SECONDS))

  while ((IS_SCRIPT_LOST + has_ended == 0 && EPOCHREALTIME < deadline)); do
    read_rest
    has_ended="$?"

    if [[ ${UNREAD_TEXT} == *"${wanted}"* ]]; then
      typeset -g UNREAD_TEXT="${UNREAD_TEXT#*"${wanted}"}"

      return 0
    fi

    command sleep 0.05
  done

  typeset -gi IS_SCRIPT_LOST=1
  fail_check "prompt" "never printed: ${wanted}, in: ${TERMINAL_TEXT}"

  return 1
}

# Checks that each of these processes ends.
expect_ended() {
  local process_id still_running=""
  local -F deadline=$((EPOCHREALTIME + PROMPT_TIMEOUT_SECONDS))

  for process_id in "$@"; do
    while kill -0 "${process_id}" 2> /dev/null; do
      if ((EPOCHREALTIME > deadline)); then
        still_running+=" ${process_id}"
        break
      fi

      command sleep 0.05
    done
  done

  expect_equal "processes still running" "" "${still_running}"

  return 0
}

# Checks that the record holds nothing private.
expect_private_record() {
  local computer record

  computer="$(hostname)"
  record="$(read_record)"
  expect_missing "private text" "${PRIVATE_TEXT}" "${record}"
  expect_missing "user's name" "$(id -un)" "${record}"
  expect_missing "home folder" "${SANDBOX}" "${record}"
  expect_missing "host's name" "${computer%%.*}" "${record}"

  return 0
}

# Waits for the script to refuse, and checks its message, and that no push was
# asked for.
expect_refusal() {
  expect_script_status 1
  expect_contains "message" "${1}" "${TERMINAL_TEXT}"
  expect_equal "sudo calls" "none" "$(read_or_none "${SANDBOX}/sudo-calls")"

  return 0
}

# Checks that a case's row in the record matched, and what was observed.
#
# - It takes the case, the check's label and the observation.
expect_row() {
  local case_text line row=""

  case_text="$(read_record)"
  case_text="${case_text#*"## ${1}"$'\n'}"
  case_text="${case_text%%$'\n'"## "*}"

  for line in "${(@f)case_text}"; do
    if [[ ${line} == "| ${2} |"* ]]; then
      row="${line}"
    fi
  done

  expect_contains "${1}: ${2}" "| ${3} | match |" "${row}"

  return 0
}

# Waits for the script to end, and checks its exit status, and that it kept to
# the rules every run does.
expect_script_status() {
  local -F deadline=$((EPOCHREALTIME + PROMPT_TIMEOUT_SECONDS))

  while [[ ${IS_SCRIPT_LOST} == 0 && ! -s ${SANDBOX}/script-status &&
    ${EPOCHREALTIME} -lt ${deadline} ]]; do
    read_rest
    command sleep 0.05
  done

  read_rest
  zpty -d real_tests
  expect_equal "script's status" "${1}" \
    "$(read_if_present "${SANDBOX}/script-status")"
  expect_clean_run "${TERMINAL_TEXT}"
  expect_missing "unset names" "parameter not set" "${TERMINAL_TEXT}"
  expect_equal "sudo or launchctl from the script itself" "" \
    "$(read_if_present "${SANDBOX}/script-misuse")"
  expect_equal "scratch folders left" "" \
    "$(print -rl -- "${SANDBOX}"/temporary/*(N))"
  expect_private_record

  return 0
}

# Prints every process started by this one, and by those.
list_descendants() {
  local child
  local -a children

  children=(${(f)"$(pgrep -P "${1}")"})

  for child in "${children[@]}"; do
    print -r -- "${child}"
    list_descendants "${child}"
  done

  return 0
}

# Types Ctrl+C.
press_interrupt() {
  zpty -w -n real_tests $'\x03'

  return "$?"
}

# Prints the newest record.
read_record() {
  local -a records=("${RECORDS_DIR}"/*.md(Nom))

  read_if_present "${records[1]:-/nowhere}"

  return 0
}

# Reads whatever the script has printed, and returns 1 once it has ended.
#
# - Never send zpty's own errors to /dev/null. This shell's stderr could then
#   stay there, which hid every later failure's message (tested 2027-01-02).
read_rest() {
  local chunk REPLY=""
  local -i read_status=0

  while ((read_status == 0)); do
    chunk=""
    zpty -r -t real_tests chunk
    read_status="$?"

    # A failed read can leave the last text in place.
    if ((read_status == 0)); then
      add_output "${chunk}"
    fi
  done

  # zpty returns 2 when the command has finished, and 1 when it's only quiet.
  return "$((read_status == 2))"
}

# Runs the script's copy to its end with no terminal, as `call` does.
run_without_terminal() {
  call /usr/bin/env "HOME=${SANDBOX}/home" "TMPDIR=${SANDBOX}/temporary" \
    /bin/zsh -f "${SANDBOX}/repo/scripts/real-tests.zsh" "$@" < /dev/null

  return 0
}

# Starts the script's copy on a terminal of its own, with these arguments.
#
# - The shell around it handles INT, so Ctrl+C ends only what the script's copy
#   lets it end, and its status is still written.
#
# - The one inside that notes its own process ID, which the script then keeps.
start_script() {
  local launcher='print -r -- "${$}" > "${0}"; exec "$@"'
  local wrapper='trap ":" INT; "$@"; print -r -- "$?" > "${0}"'
  local REPLY="" TTY=""
  local -a words=(
    /usr/bin/env "HOME=${SANDBOX}/home" "TMPDIR=${SANDBOX}/temporary"
    /bin/zsh -fc "${wrapper}" "${SANDBOX}/script-status"
    /bin/zsh -fc "${launcher}" "${SANDBOX}/script-pid"
    /bin/zsh -f "${SANDBOX}/repo/scripts/real-tests.zsh" "$@"
  )

  rm -f -- "${SANDBOX}"/script-{pid,status}
  typeset -g TERMINAL_TEXT="" UNREAD_TEXT=""
  typeset -gi IS_SCRIPT_LOST=0

  # `exec` leaves no copy of this shell there to run its cleanup.
  zpty -b real_tests "exec ${(j: :)${(@q)words}}"

  return 0
}
