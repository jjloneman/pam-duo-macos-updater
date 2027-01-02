# Runs the tool for a case, and waits for its helper.
#
# - Sourced by `scripts/real-tests.zsh`.

# How long past the helper's own limit to wait for it to end.
typeset -gri HELPER_MARGIN_SECONDS=30

# How long to rest between looks for the helper, in hundredths of a second.
#
# - Each look starts a `ps`, so it rests longer than the watcher does.
typeset -gri HELPER_PAUSE_HUNDREDTHS=50

# Runs what a case needs, and waits until the helper has ended too.
#
# - The signal trap is a handler, never an ignore, as the tool would inherit an
#   ignore and Ctrl+C would do nothing to it.
#
# - It lasts until the person says they've stopped, as a second Ctrl+C may come
#   once the tool has ended, and would otherwise end this script.
run_and_settle() {
  setopt local_options local_traps
  trap ':' INT

  case "${1}" in
    build)
      run_tool build --reinstall

      return 0
      ;;
    close)
      wait_for_window
      ;;
    *)
      run_tool rebuild --reinstall
      ;;
  esac

  wait_for_helper

  if [[ ${1} == interrupt-* ]]; then
    pause "Press Return once you've stopped pressing Ctrl+C."
  fi

  return 0
}

# Runs the tool, and notes the status it ended with.
#
# - Its output is kept as well as shown, so what it said can be read. `tee -i`
#   outlives Ctrl+C.
#
# - A trap that runs resets `pipestatus`, so the status goes through a file,
#   written inside the pipeline.
run_tool() {
  rm -f -- "${SCRATCH_DIR:?}"/{output,status}

  {
    # This side of the pipeline is a shell of its own, and has to outlive Ctrl+C
    # to write the status. zsh 5.9 does so without this (tested 2027-01-02), but
    # this doesn't count on it.
    trap ':' INT
    "${TOOL_PATH}" "$@"
    print -r -- "$?" > "${SCRATCH_DIR}/status"
  } 2>&1 | tee -i "${SCRATCH_DIR}/output"

  if [[ -r ${SCRATCH_DIR}/status ]]; then
    OBSERVED[exit]="$(< "${SCRATCH_DIR}/status")"
  fi

  return 0
}

# Waits until no helper is running, or its time is well up.
#
# - Ctrl+C or a closed window ends the tool at once, but the helper may go on
#   waiting for its proof.
#
# - It doesn't wait for the mark to go, as one from before a restart, or from a
#   failed restore, stays when no helper is left to clear it.
wait_for_helper() {
  local -i deadline=$((EPOCHSECONDS + CONFIRM_TIMEOUT + HELPER_MARGIN_SECONDS))
  local -i has_said_so=0

  while ((EPOCHSECONDS < deadline)); do
    if ! is_helper_running; then
      return 0
    fi

    if ((has_said_so == 0)); then
      print -r -- "Waiting for the helper to end, up to" \
        "$((CONFIRM_TIMEOUT + HELPER_MARGIN_SECONDS)) seconds..."
      has_said_so=1
    fi

    zselect -t "${HELPER_PAUSE_HUNDREDTHS}"
  done

  return 0
}

# Waits until the person has closed the window the `close` case's install is in.
#
# - Return can come while that install still builds, and judging it then would
#   leave it to replace the module with nothing watching.
wait_for_window() {
  local question="Press Return here once you've closed that window."

  pause "${question}"
  read_watch

  while ((${#SWAP_TIMES} == 0)); do
    print -r -- "That install hasn't replaced the module yet."

    if ask_yes "Has it ended, or never started?"; then
      return 0
    fi

    pause "${question}"
    read_watch
  done

  return 0
}
