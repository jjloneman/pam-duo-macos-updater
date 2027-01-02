# Chooses the cases, and takes each one from its instructions to its result.
#
# - Sourced by `scripts/real-tests.zsh`.

# Every case, in the order they're offered.
#
# - `cached-ticket` is first because an approval lasts 5 minutes, and `restart`
#   is last because it ends the run.
typeset -gra CASE_NAMES=(
  cached-ticket build approve deny no-ticket interrupt-before interrupt-restore
  close restart
)

# What each case does, in a line.
typeset -grA CASE_SUMMARIES=(
  after-restart "finish the restart case, once the Mac is back"
  approve "approve an install"
  build "build without installing"
  cached-ticket "install while sudo still has an approval"
  close "close the terminal during the proof"
  deny "deny the second push, and see the old module come back"
  interrupt-before "press Ctrl+C before the swap"
  interrupt-restore "press Ctrl+C twice while the proof waits"
  no-ticket "install while sudo keeps no approval"
  restart "restart the Mac during the proof"
)

# Asks what a case needs to be true, and succeeds if it is.
confirm_case() {
  case "${1}" in
    cached-ticket)
      if ! ask_yes "In the last minute, did you approve a push in THIS \
window, from install-helper or \"sudo -v\"?"; then
        print -r -- "Run \"sudo -v\" in this window, then at once:"
        print -r -- "  ${(q)REPO_DIR}/scripts/real-tests.zsh cached-ticket"

        return 1
      fi
      ;;
    restart)
      if ! ask_yes "In the playbook's step 2, did a denied sudo end at a \
Password: prompt?"; then
        print -r -- "Skip this case: you might not get back in with sudo."

        return 1
      fi
      ;;
    *) ;;
  esac

  return 0
}

# Asks whether to run a case, and succeeds on a yes.
#
# - Otherwise ANSWER says whether to skip this one or stop.
offer_case() {
  ask_choice "Run ${1} (${CASE_SUMMARIES[${1}]})?" y n stop

  [[ ${ANSWER} == y ]]

  return "$?"
}

# Explains a case, and notes what it needs before anything is installed.
prepare_case() {
  local case_name="${1}"

  explain_case "${case_name}"
  start_record
  note_before

  # What was seen before the restart is still needed if this has to run again.
  if [[ ${case_name} != after-restart ]]; then
    if ! clear_watch; then
      return 1
    fi
  fi

  # The setting may be on from the moment the person reads how to add it.
  if [[ ${case_name} == no-ticket ]]; then
    if ! : > "${SETTING_NOTE}"; then
      fail "couldn't write ${SETTING_NOTE}"

      return 1
    fi
  fi

  pause "Press Return to start, or Ctrl+C to stop here."

  if [[ ${case_name} == restart ]]; then
    save_restart

    return "$?"
  fi

  return 0
}

# Runs one case to its end, and returns 1 if anything didn't match.
run_case() {
  local case_name="${1}"
  local -i failed=0

  if ! prepare_case "${case_name}"; then
    return 1
  fi

  if ! start_watcher; then
    return 1
  fi

  run_and_settle "${case_name}"
  stop_watcher

  if [[ ${case_name} == restart ]]; then
    abandon_restart

    return 1
  fi

  # A new module was proven, so the notes would only mislead a later run.
  if [[ ${case_name} == after-restart && ${OBSERVED[exit]:-} == 0 ]]; then
    rm -f -- "${RESTART_FILE}"
  fi

  start_case_table "${case_name}"
  observe_case

  # What was asked comes last, so all of this is recorded first.
  if ! judge "${case_name}" "${(@)CHECK_NAMES:#(pushes|setting|sudo)}"; then
    failed=1
  fi

  if ! ask_and_judge "${case_name}"; then
    failed=1
  fi

  return "${failed}"
}

# Runs a case if it's ready to, and says so when it doesn't match.
run_case_if_ready() {
  if ! check_ready "${1}"; then
    return 1
  fi

  if ! run_case "${1}"; then
    say_stopped "${1}"

    return 1
  fi

  return 0
}

# Runs the cases asked for, or offers each one, stopping at the first that
# doesn't match.
run_cases() {
  local case_name
  local -a chosen=("$@")

  if ((${#} == 0)); then
    chosen=("${CASE_NAMES[@]}")
  fi

  if ! start_session "${(@)chosen:#build}"; then
    return 1
  fi

  for case_name in "${chosen[@]}"; do
    if ((${#} == 0)); then
      if ! offer_case "${case_name}"; then
        if [[ ${ANSWER} == stop ]]; then
          break
        fi

        continue
      fi
    fi

    if confirm_case "${case_name}"; then
      if ! run_case_if_ready "${case_name}"; then
        return 1
      fi
    elif ((${#} > 0)); then
      return 1
    fi
  done

  print -r -- ""
  print -r -- "Every case that ran matched. Record: ${RECORD_FILE:-none}"

  return 0
}

# Says that a case went wrong, where its record is, and how to go back.
#
# - It also covers a case that was never tested, or that an error stopped.
say_stopped() {
  print -r -- ""
  print -r -- "${1} didn't go as expected, so this stopped."
  print -r -- "Record: ${RECORD_FILE}"
  explain_undo "${1}"

  return 0
}

# Gets ready for a run, and refuses one that couldn't be trusted.
#
# - It takes the cases that install something, if any will run.
start_session() {
  # The mark is what finishing a restart is about, so it may be there.
  if [[ ${1:-} != after-restart ]]; then
    if ! check_nothing_left; then
      return 1
    fi
  fi

  if ((${#} == 0)); then
    return 0
  fi

  if ! check_install_ready; then
    return 1
  fi

  warn_if_check_due

  if ! ask_yes "Is a root shell open in a window of its own?"; then
    fail "open one first: it's the way back if sudo stops working"

    return 1
  fi

  return 0
}
