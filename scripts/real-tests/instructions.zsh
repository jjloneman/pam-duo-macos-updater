# What the person at the terminal is told, before and during each case.
#
# - Sourced by `scripts/real-tests.zsh`. Each case's undo is printed before
#   anything starts.

# Says what one case does, and what the person has to do in it.
explain_case() {
  local case_name="${1}"

  print -r -- ""
  print -r -- "=== ${case_name}: ${CASE_SUMMARIES[${case_name}]} ==="
  print -r -- ""
  explain_undo "${case_name}"
  print -r -- ""
  print -r -- "What to do:"
  print_steps "${case_name}"
  print -r -- ""

  return 0
}

# Says how to check that sudo still works, in another window.
#
# - The password can't stand in for Duo, as in the install's own proof.
explain_sudo_check() {
  print -r -- ""
  print -r -- "In another window, not the root one, run these, and approve the"
  print -r -- "1 push they send:"
  print -r -- ""
  print -r -- "  sudo -k"
  print -r -- "  SUDO_ASKPASS=/usr/bin/false sudo -A /usr/bin/true"
  print -r -- '  echo "exit $?"'
  print -r -- ""

  return 0
}

# Says how to go back to how things were before the case.
explain_undo() {
  print -r -- "To undo it:"

  if [[ ${1} == build ]]; then
    print -r -- "  Nothing to undo, as nothing is installed."

    return 0
  fi

  if [[ ${1} == no-ticket ]]; then
    print -r -- "  First take the sudo setting away again, in the root window:"
    print -r -- "    rm -f ${SUDOERS_FILE}"
  fi

  print -r -- "  If sudo stops working, or the old module doesn't come back" \
    "within"
  print -r -- "  ${CONFIRM_TIMEOUT} seconds, run these in the root window:"
  print -r -- "    cp -p ${SPARE_MODULE_PATH} ${PAM_MODULE_PATH}.new"
  print -r -- "    mv -f ${PAM_MODULE_PATH}.new ${PAM_MODULE_PATH}"
  print -r -- "    rm -f ${SWAPPED_FLAG}"
  print -r -- "    rm -f ${CONFIRMED_FLAG}"

  return 0
}

# Prints a case's own steps, which come after its undo.
print_steps() {
  case "${1}" in
    after-restart | approve | cached-ticket)
      print -r -- "  Approve both pushes."
      ;;
    build)
      print -r -- "  Nothing. No push should come."
      ;;
    close)
      print_steps_close
      ;;
    deny)
      print -r -- "  Approve the first push. Deny the second, each time it's"
      print -r -- "  sent. Then wait ${CONFIRM_TIMEOUT} seconds for the old"
      print -r -- "  module to come back."
      ;;
    interrupt-before)
      print -r -- "  While the FIRST push waits, press Ctrl+C here. Then deny"
      print -r -- "  that push."
      ;;
    interrupt-restore)
      print_steps_interrupt_restore
      ;;
    no-ticket)
      print_steps_no_ticket
      ;;
    restart)
      print_steps_restart
      ;;
    *)
      fail "no steps are written for ${1}"

      return 1
      ;;
  esac

  return 0
}

# Prints the steps for closing the terminal, which has to be another window.
print_steps_close() {
  print -r -- "  1. Open a new, plain Terminal window, without tmux, and run:"
  print -r -- "       ${(q)TOOL_PATH} rebuild --reinstall"
  print -r -- "  2. Approve the first push."
  print -r -- "  3. While the second waits, close that window, and choose"
  print -r -- "     Terminate Processes if asked. Never approve that push."
  print -r -- "  4. Deny it, and come back here."
  print -r -- "  This may fail until issue 28 is fixed."

  return 0
}

# Prints the steps for interrupting the proof twice.
print_steps_interrupt_restore() {
  print -r -- "  Approve the first push. While the SECOND waits, press Ctrl+C"
  print -r -- "  here twice, quickly. Then deny that push. Never approve it."
  print -r -- "  Issue 28 says a second signal during the restore can break it."
  print -r -- "  That signal needs to land within milliseconds, so a pass here"
  print -r -- "  doesn't settle that issue."

  return 0
}

# Prints the steps for an install whose first approval isn't kept.
print_steps_no_ticket() {
  print -r -- "  1. In the root window, have sudo keep no approval:"
  print -r -- "       print 'Defaults timestamp_timeout=0' > ${SUDOERS_FILE}"
  print -r -- "       chmod 440 ${SUDOERS_FILE}"
  print -r -- "       visudo -c"
  print -r -- "     It must list ${SUDOERS_FILE:t} as parsed OK. If it doesn't,"
  print -r -- "     undo it now, and stop here with Ctrl+C."
  print -r -- "  2. Approve the 1 push. The install should then give up."

  return 0
}

# Prints the steps for restarting during the proof.
print_steps_restart() {
  print -r -- "  Save your work first, as the restart doesn't ask."
  print -r -- "  1. Approve the first push, and deny the second, each time."
  print -r -- "  2. Within 2 minutes of approving the first, run this in the"
  print -r -- "     root window:"
  print -r -- "       if /bin/ls ${SWAPPED_FLAG}; then"
  print -r -- "         /sbin/shutdown -r now"
  print -r -- "       fi"
  print -r -- "  3. Log in again. Before using sudo, open a window and run:"
  print -r -- "       ${(q)REPO_DIR}/scripts/real-tests.zsh after-restart"

  return 0
}
