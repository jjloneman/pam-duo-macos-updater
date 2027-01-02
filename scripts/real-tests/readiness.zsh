# Checks that a case can start, and refuses when its result couldn't be trusted
# or undone.
#
# - Sourced by `scripts/real-tests.zsh`.

# How long the helper waits for the second approval, read from the helper.
typeset -g CONFIRM_TIMEOUT=""

# There while sudo may still be set to forget every approval.
typeset -gr SETTING_NOTE="${RECORDS_DIR}/sudo-setting-on"

# The copy of the working module the playbook has the owner make, which every
# undo uses.
typeset -gr SPARE_MODULE_PATH="${PAM_MODULE_PATH}.before-tests"

# The setting the `no-ticket` case has the owner add, in a file of its own.
typeset -gr SUDOERS_FILE="/etc/sudoers.d/pam-duo-real-tests"

# Asks whether the sudo setting is gone, and succeeds once it is.
#
# - Left on, it would fail every later install, in the tests and after them.
# - Only root can look, so this has to ask.
ask_setting_removed() {
  print -r -- ""
  print -r -- "Take the sudo setting away again now, in the root window:"
  print -r -- "  rm -f ${SUDOERS_FILE}"

  if ! ask_yes "Is it gone?"; then
    fail "remove ${SUDOERS_FILE} before running anything else"

    return 1
  fi

  rm -f -- "${SETTING_NOTE}"

  return "$?"
}

# Succeeds if an install could start from here, and be undone.
check_install_ready() {
  if ! is_helper_current; then
    return 1
  fi

  if ! read_confirm_timeout; then
    return 1
  fi

  if [[ ! -f ${SPARE_MODULE_PATH} ]]; then
    fail "${SPARE_MODULE_PATH} is missing: see \"Get your ways back ready\"" \
      "in docs/playbooks/real-tests.md"

    return 1
  fi

  if ! check_none_waiting; then
    return 1
  fi

  if [[ -e ${SETTING_NOTE} ]]; then
    ask_setting_removed

    return "$?"
  fi

  return 0
}

# Succeeds if no install is still waiting for its approval.
check_none_waiting() {
  if is_helper_running; then
    fail "an earlier install is still waiting; try again in a few minutes"

    return 1
  fi

  return 0
}

# Succeeds if nothing is left from an install that never finished.
check_nothing_left() {
  local leftovers

  if [[ -e ${RESTART_FILE} ]]; then
    fail "the restart case isn't finished: run" \
      "scripts/real-tests.zsh after-restart"

    return 1
  fi

  # A waiting install has the same files, and undoing it by hand would break it.
  if ! check_none_waiting; then
    return 1
  fi

  leftovers="$(list_leftovers)"

  if [[ ${leftovers} != none ]]; then
    fail "an earlier install left something behind (${leftovers}): see \"Put" \
      "the old module back\" in docs/playbooks/real-tests.md"

    return 1
  fi

  return 0
}

# Succeeds if one case can start.
#
# - Building alone needs no helper, and no way back.
check_ready() {
  if ! check_nothing_left; then
    return 1
  fi

  if [[ ${1} == build ]]; then
    return 0
  fi

  check_install_ready

  return "$?"
}

# Succeeds if the helper is running for any install.
#
# - It runs as root, so this looks for it in ps. Its arguments tell it from a
#   program that only has the file open, such as an editor.
#
# - A ps that fails, as Ctrl+C can make it, counts as running, so that nothing
#   starts or is judged too early.
is_helper_running() {
  local running_commands

  if ! running_commands="$(ps -axww -o command=)"; then
    return 0
  fi

  [[ ${running_commands} == *"${HELPER_PATH} "* ]]

  return "$?"
}

# Prints what an install left behind, or `none`.
list_leftovers() {
  local -a leftovers=()

  if [[ -e ${CONFIRMED_FLAG} ]]; then
    leftovers+=("proof")
  fi

  if [[ -e ${PAM_MODULE_PATH}.new ]]; then
    leftovers+=("staged module")
  fi

  if [[ -e ${SWAPPED_FLAG} ]]; then
    leftovers+=("mark")
  fi

  print -r -- "${(j:, :)leftovers:-none}"

  return 0
}

# Sets CONFIRM_TIMEOUT from the helper's own constant, so a changed limit can't
# be misjudged here.
read_confirm_timeout() {
  local -a limits

  limits=(${(f)"$(sed -nE \
    's/^typeset -gri CONFIRM_TIMEOUT_SECONDS=([0-9]{1,4})$/\1/p' \
    "${HELPER_PATH}")"})

  if ((${#limits} != 1)); then
    fail "couldn't read how long ${HELPER_PATH} waits"

    return 1
  fi

  typeset -g CONFIRM_TIMEOUT="${limits[1]}"

  return 0
}

# Warns when the daily check is due, which could take the build's turn.
warn_if_check_due() {
  local -i hour

  hour="$(strftime %-H "${EPOCHSECONDS}")"

  if ((hour == CHECK_HOUR || hour + 1 == CHECK_HOUR)); then
    print -r -- "Note: the daily check runs at ${CHECK_HOUR}:00. Stay clear" \
      "of it, as the two would wait for each other."
  fi

  return 0
}
