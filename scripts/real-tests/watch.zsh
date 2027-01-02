# Watches the installed module's file while an install runs.
#
# - Sourced by `scripts/real-tests.zsh`.

# What the last look saw: the module's file number, and whether the mark was
# there, as `yes` or `no`.
typeset -g LAST_LOOK=""

# What the watcher saw: a line of the time and a look, each time a look differed
# from the one before, and once more as it stopped.
#
# - It's beside the records, so it's still there after a restart.
typeset -gr WATCH_FILE="${RECORDS_DIR}/watch"

# How long the watcher rests between looks, in hundredths of a second.
typeset -gri WATCH_PAUSE_HUNDREDTHS=10

# The watcher's process ID, while it runs.
typeset -g WATCHER_PID=""

# Forgets what an earlier case's watcher saw.
clear_watch() {
  if ! : > "${WATCH_FILE}"; then
    fail "couldn't empty ${WATCH_FILE}"

    return 1
  fi

  return 0
}

# Sets LAST_LOOK from the module's file and its mark.
#
# - It reads the file's number without `$( )`, which ten times a second would
#   start as many processes.
look_at_module() {
  local mark=no
  local -A details=(inode 0)

  zstat -H details -- "${PAM_MODULE_PATH}" 2> /dev/null

  if [[ -e ${SWAPPED_FLAG} ]]; then
    mark=yes
  fi

  typeset -g LAST_LOOK="${details[inode]:-0} ${mark}"

  return 0
}

# Writes the last look down, with the time.
note_look() {
  print -r -- "${EPOCHREALTIME} ${LAST_LOOK}" >> "${WATCH_FILE}"

  return "$?"
}

# Prints the module's file number, or 0 if it has no file.
#
# - Replacing the file always changes it, even when the contents don't.
read_file_number() {
  local -A details

  if ! zstat -H details -- "${PAM_MODULE_PATH}" 2> /dev/null; then
    print -r -- 0

    return 0
  fi

  print -r -- "${details[inode]}"

  return 0
}

# Starts watching, after whatever was already seen.
start_watcher() {
  setopt local_options no_bg_nice

  if ! : >> "${WATCH_FILE}"; then
    fail "couldn't write ${WATCH_FILE}"

    return 1
  fi

  watch_module "${$}" &
  typeset -g WATCHER_PID="${!}"

  return 0
}

# Stops the watcher, if it's running, and takes one last look for it.
#
# - The old module can come back just before the tool ends, within the watcher's
#   pause. Without this, a good `deny` case missed it in 2 of 6 tries (tested
#   2027-01-02).
stop_watcher() {
  if [[ -n ${WATCHER_PID} ]]; then
    kill "${WATCHER_PID}" 2> /dev/null
    wait "${WATCHER_PID}" 2> /dev/null
    look_at_module
    note_look
  fi

  typeset -g WATCHER_PID=""

  return 0
}

# Writes a line to WATCH_FILE each time the module or its mark changes, for as
# long as the process it's given lives.
#
# - A replacement undone within one pause is missed, so a count is the least
#   there were.
watch_module() {
  local last_seen=""
  local -i parent="${1}"

  while kill -0 "${parent}" 2> /dev/null; do
    look_at_module

    if [[ ${LAST_LOOK} != "${last_seen}" ]]; then
      note_look
      last_seen="${LAST_LOOK}"

      # A restart may come at any moment, so have it on disk.
      sync
    fi

    zselect -t "${WATCH_PAUSE_HUNDREDTHS}"
  done

  return 0
}
