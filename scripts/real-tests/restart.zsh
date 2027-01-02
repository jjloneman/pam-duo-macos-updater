# Carries the restart case across the restart, and finishes it afterwards.
#
# - Sourced by `scripts/real-tests.zsh`.

# How many hex digits a SHA-256 checksum has, as `shasum -a 256` prints it.
typeset -gri CHECKSUM_LENGTH=64

# What the restart case leaves for afterwards, a line each: the boot session's
# ID, the module's file number and checksum from before, and the record's name.
# A fifth, `match` or `mismatch`, comes once what the restart left is judged.
typeset -gr RESTART_FILE="${RECORDS_DIR}/restart-pending"

# The boot session, the record's name, and `match`, `mismatch` or nothing yet,
# which load_restart sets with BEFORE_NUMBER and BEFORE_CHECKSUM.
typeset -g RESTART_BOOT="" RESTART_RECORD="" RESTART_VERDICT=""

# Forgets a restart that never came.
#
# - It asks first. A restart ends the helper a moment before it ends this
#   script, and by then the notes must not be gone.
abandon_restart() {
  print -r -- "The install ended before a restart, so nothing was tested."
  pause "If the Mac isn't restarting, press Return to forget this case."
  rm -f -- "${RESTART_FILE}"
  add_line ""
  add_line "## restart"
  add_line ""
  add_line "Not tested: the install ended before a restart."

  return 0
}

# Sets what the mark and the module's file say happened, from the playbook's
# table of outcomes.
#
# - The new module's number is the first one the watcher saw after the old one.
#   Without it nothing was swapped, so nothing can be said.
classify_restart() {
  local checksum new_number number

  checksum="$(checksum_of "${PAM_MODULE_PATH}")"
  number="$(read_file_number)"
  new_number="${SWAP_NUMBERS[1]:-}"
  OBSERVED[state]=unclear

  if [[ -z ${new_number} ]]; then
    OBSERVED[state]="no swap was seen"
  elif [[ -e ${SWAPPED_FLAG} ]]; then
    if [[ ${number} == "${new_number}" ]]; then
      OBSERVED[state]="new module with the mark"
    fi
  elif [[ ${number} == "${new_number}" ]]; then
    OBSERVED[state]="new module without the mark"
  elif [[ ${checksum} == "${BEFORE_CHECKSUM}" ]]; then
    OBSERVED[state]="old module without the mark"
  fi

  return 0
}

# Offers to forget a restart that can't be finished, and returns 1.
discard_restart() {
  print -r -- "${1}"

  if ask_yes "Forget the unfinished restart case?"; then
    rm -f -- "${RESTART_FILE}"
  fi

  return 1
}

# Judges what the restart left, then installs once more and judges that.
finish_restart() {
  local -i failed=0

  if ! read_confirm_timeout; then
    return 1
  fi

  if ! resume_restart; then
    return 1
  fi

  if ! judge_restart; then
    failed=1
  fi

  # Going on would take the unproven module for the one that works.
  if [[ ${OBSERVED[state]} != "new module without the mark" ]]; then
    if ! install_after_restart; then
      failed=1
    fi
  else
    failed=1
  fi

  if ((failed == 1)); then
    say_stopped after-restart

    return 1
  fi

  print -r -- "The restart case matched. Record: ${RECORD_FILE}"

  return 0
}

# Installs once more, which should finish what the restart cut short.
install_after_restart() {
  print -r -- "First, do the playbook's \"Get your ways back ready\" again, but"
  print -r -- "skip its item 3, or you might lose the good copy of the module."

  if ! start_session after-restart; then
    return 1
  fi

  if ! run_case after-restart; then
    offer_retry

    return 1
  fi

  return 0
}

# Judges what the restart left, before anything else is installed.
#
# - Whatever state it left, the next install should finish an earlier one if the
#   mark is there.
#
# - Only the first try judges, and the notes keep its verdict. A later one sees
#   what the last try's install left, which can look better or worse.
judge_restart() {
  local mark=no verdict=match

  if [[ -e ${SWAPPED_FLAG} ]]; then
    mark=yes
  fi

  read_watch
  classify_restart
  expect_result after-restart earlier "${mark}"

  if [[ -n ${RESTART_VERDICT} ]]; then
    print -r -- "An earlier try judged the restart: ${RESTART_VERDICT}."

    [[ ${RESTART_VERDICT} == match ]]

    return "$?"
  fi

  OBSERVED[warning]="$(read_status_warning)"
  expect_result after-restart state \
    "new module with the mark or old module without the mark"
  expect_result after-restart warning "${mark}"
  start_case_table "after the restart"

  if ! judge after-restart state warning; then
    verdict=mismatch
  fi

  if ! print -r -- "${verdict}" >> "${RESTART_FILE}"; then
    fail "couldn't write ${RESTART_FILE}"

    return 1
  fi

  [[ ${verdict} == match ]]

  return "$?"
}

# Reads RESTART_FILE, and returns 1 unless every line is what it should be.
#
# - It's in a folder other programs of this user can write to, so it's only ever
#   data, and the record must be one in the records folder.
load_restart() {
  local restart_text
  local -a lines

  if [[ ! -f ${RESTART_FILE} || ! -r ${RESTART_FILE} ]]; then
    return 1
  fi

  restart_text="$(< "${RESTART_FILE}")"
  lines=("${(@f)restart_text}")

  if ((${#lines} < 4 || ${#lines} > 5)); then
    return 1
  fi

  if [[ -z ${lines[1]} || ${lines[1]} == *[^0-9A-Fa-f-]* ||
    ${lines[2]} != <-> || ${#lines[3]} != "${CHECKSUM_LENGTH}" ||
    ${lines[3]} == *[^0-9a-f]* || ${lines[4]} == *[^0-9T-]* ||
    ${lines[5]:-match} != (match|mismatch) ]]; then
    return 1
  fi

  typeset -g RESTART_BOOT="${lines[1]}" BEFORE_NUMBER="${lines[2]}"
  typeset -g BEFORE_CHECKSUM="${lines[3]}" RESTART_RECORD="${lines[4]}"
  typeset -g RESTART_VERDICT="${lines[5]:-}"

  return 0
}

# Asks whether to keep the case, if its last install proved nothing.
#
# - A missed push or no network shouldn't cost the owner another restart.
offer_retry() {
  if [[ ! -e ${RESTART_FILE} ]]; then
    return 0
  fi

  if ! ask_yes "Keep this case, so you can run after-restart again?"; then
    rm -f -- "${RESTART_FILE}"
  fi

  return 0
}

# Prints the ID macOS gives this boot, which a restart changes.
read_boot_session() {
  sysctl -n kern.bootsessionuuid

  return "$?"
}

# Reads the unfinished case, and succeeds if the Mac has restarted since.
#
# - It goes on with that case's record, unless someone moved it.
resume_restart() {
  local boot_session record_file

  if [[ ! -e ${RESTART_FILE} ]]; then
    fail "there's no restart case to finish"

    return 1
  fi

  if ! load_restart; then
    discard_restart "The notes from before the restart can't be read."

    return 1
  fi

  if ! boot_session="$(read_boot_session)"; then
    fail "couldn't tell whether the Mac has restarted"

    return 1
  fi

  if [[ ${boot_session} == "${RESTART_BOOT}" ]]; then
    discard_restart "The Mac hasn't restarted since the restart case began."

    return 1
  fi

  record_file="${RECORDS_DIR}/${RESTART_RECORD}.md"

  if [[ -f ${record_file} && ! -L ${record_file} ]]; then
    typeset -g RECORD_FILE="${record_file}"
  else
    start_record
  fi

  return 0
}

# Writes down what finish_restart needs, before anything is installed.
#
# - The rename leaves the whole file or none of it, and the flush has it on disk
#   before the restart.
save_restart() {
  local boot_session

  if ! boot_session="$(read_boot_session)"; then
    fail "couldn't tell this boot from the next"

    return 1
  fi

  if ! print -rl -- "${boot_session}" "${BEFORE_NUMBER}" \
    "${BEFORE_CHECKSUM}" "${${RECORD_FILE:t}%.md}" > "${RESTART_FILE}.new"; then
    fail "couldn't write ${RESTART_FILE}.new"

    return 1
  fi

  if ! mv -f -- "${RESTART_FILE}.new" "${RESTART_FILE}"; then
    fail "couldn't write ${RESTART_FILE}"

    return 1
  fi

  sync

  return 0
}
