# What the install tests share: stand-ins for sudo, the helper it runs, and the
# modules an install uses.
#
# - Set HELPER_STATUS and SWAP_MARKER first, and source this after
#   test/module_helpers.zsh and the module itself.

# Stands in for `lib/touch_id.zsh`.
is_touch_id_kept_out() {
  succeeds touch-id

  return "$?"
}

# Plays the helper: installs the module, marks the swap, and ends.
#
# - It takes the module and the run's ID.
play_helper() {
  print -r -- "helper output"

  if succeeds replacement; then
    cp -- "${1}" "${PAM_MODULE_PATH}"
  fi

  if [[ -n ${SWAP_MARKER} ]]; then
    print -r -- "${SWAP_MARKER/#%run/${2}}" > "${SWAPPED_FLAG}"
  fi

  return "${HELPER_STATUS}"
}

# Stands in for `lib/reports.zsh`.
report_helper_failure() {
  print -r -- "helper failed: ${1}, ${2}"

  return 0
}

# Stands in for `lib/downloads.zsh`, with the file's text as its checksum.
sha256_of() {
  if ! succeeds "${1:t}"; then
    fail "couldn't read ${1}"

    return 1
  fi

  print -r -- "sum of $(< "${1}")"

  return 0
}

# Stands in for sleep, so a wait takes no time to speak of.
#
# - A test can name a run in LATE_RUN, whose swap lands as the last wait ends.
sleep() {
  local wait_count

  record_call "sleep ${1}"

  wait_count="$(read_calls | grep -c '^sleep')"

  if [[ -n ${LATE_RUN:-} && ${wait_count} == "${SWAP_WAIT_SECONDS}" ]]; then
    print -r -- "${LATE_RUN}" > "${SWAPPED_FLAG}"
  fi

  command sleep 0.02

  return "$?"
}

# Stands in for sudo, and for the helper it runs.
#
# - A proof is recorded with the program sudo would ask for a password.
sudo() {
  case "${1}" in
    -A)
      record_call "sudo $* with ${SUDO_ASKPASS:-no askpass}"
      succeeds proof
      ;;
    -k)
      record_call "sudo -k"
      ;;
    -n)
      record_call "sudo -n ${2} ${3} ${4}"
      play_helper "${3}" "${5}"
      ;;
    -v)
      record_call "sudo -v"
      succeeds approval
      ;;
    *)
      record_call "unexpected: sudo $*"

      return 97
      ;;
  esac

  return "$?"
}

# Writes an old module in place and a new one to install, as if on a new day.
write_modules() {
  rm -f -- "${SANDBOX}/calls" "${SWAPPED_FLAG}" "${SANDBOX}/build.log"
  print -r -- "old" > "${PAM_MODULE_PATH}"
  print -r -- "new" > "${SANDBOX}/new.so"
  typeset -g SWAP_WAIT_SECONDS=100

  return 0
}
