# Works out what an install did, from its status, its log and the watcher.
#
# - Sourced by `scripts/real-tests.zsh`. Each observation is a number or one of
#   a few fixed words, never text copied from a log, as Duo's library can name
#   the API host there and a build names this user's home folder.

# The module's checksum and file number, and the newest build log, from before
# the case.
typeset -g BEFORE_CHECKSUM="" BEFORE_LOG="" BEFORE_NUMBER=""

# What to add beside an observation, such as a time, by the check's name.
typeset -gA DETAILS=()

# What the helper prints once an earlier install's module is being restored.
typeset -gr EARLIER_INSTALL_LINE="an earlier install didn't finish"

# An approval is only surely fresh this soon after this script started.
#
# - sudo keeps one for 5 minutes unless it's set otherwise, and the one asked
#   about may be a minute older than this run.
typeset -gri FRESH_SECONDS=240

# What was seen, by the check's name.
typeset -gA OBSERVED=()

# How much shorter than it was a wait may look, as the watcher can see the swap
# a moment late.
typeset -gri SEEN_LATE_SECONDS=1

# When the module's file was replaced, and its new number each time.
typeset -ga SWAP_NUMBERS=() SWAP_TIMES=()

# What the tool's `status` prints about an install that never finished.
typeset -gr UNFINISHED_WARNING="WARNING: an install didn't finish"

# Prints the build log this case made, or nothing.
find_case_log() {
  local newest_log

  newest_log="$(find_newest_log)"

  if [[ ${newest_log} != "${BEFORE_LOG}" ]]; then
    print -r -- "${newest_log}"
  fi

  return 0
}

# Prints the newest build log, or nothing.
find_newest_log() {
  local -a logs=("${LOG_DIR}"/build-*.log(Nom))

  print -r -- "${logs[1]:-}"

  return 0
}

# Notes how things are before a case, to compare with afterwards.
note_before() {
  local checksum newest_log number

  checksum="$(checksum_of "${PAM_MODULE_PATH}")"
  newest_log="$(find_newest_log)"
  number="$(read_file_number)"
  typeset -g BEFORE_CHECKSUM="${checksum}" BEFORE_LOG="${newest_log}"
  typeset -g BEFORE_NUMBER="${number}"
  typeset -gA DETAILS=() OBSERVED=()

  return 0
}

# Sets OBSERVED and DETAILS from what a case left.
observe_case() {
  local log_file

  log_file="$(find_case_log)"
  read_watch
  observe_watch
  observe_log "${log_file}"
  observe_module
  observe_helper "${log_file}"
  OBSERVED[leftovers]="$(list_leftovers)"

  return 0
}

# Works out the helper's status from what the tool said about it.
#
# - It asks the tool's own report_helper_failure for the message each status
#   has, so rewording one needs no change here.
observe_helper() {
  local log_file="${1}" message output=""
  local -i helper_status

  OBSERVED[helper]="not seen"

  # The tool succeeds only when the helper did.
  if [[ ${OBSERVED[exit]:-} == 0 ]]; then
    OBSERVED[helper]=0

    return 0
  fi

  if [[ -z ${log_file} || ! -r ${SCRATCH_DIR}/output ]]; then
    return 0
  fi

  output="$(< "${SCRATCH_DIR}/output")"

  for helper_status in {1..5}; do
    message="$(report_helper_failure "${helper_status}" "${log_file}" 2>&1)"

    if [[ ${output} == *"${message%%$'\n'*}"* ]]; then
      OBSERVED[helper]="${helper_status}"
    fi
  done

  return 0
}

# Works out how the install ended from the last of its log's lines that says.
#
# - sudo or the shell may print after the helper, so it looks at a few.
observe_log() {
  local line log_text
  local -a last_lines

  OBSERVED[earlier]=no
  OBSERVED[log]="no log"

  if [[ -z ${1} || ! -r ${1} ]]; then
    return 0
  fi

  OBSERVED[log]="something else"
  log_text="$(tail -n "${SHOWN_INSTALL_LOG_LINES}" "${1}")"
  last_lines=("${(@f)log_text}")

  for line in "${last_lines[@]}"; do
    case "${line}" in
      "${EARLIER_INSTALL_LINE}"*)
        OBSERVED[earlier]=yes
        ;;
      "proven after "<->s)
        OBSERVED[log]=proven
        DETAILS[log]="after ${${line##* }%s} seconds"
        ;;
      "RESTORE FAILED"*)
        OBSERVED[log]="restore failed"
        ;;
      "restored the previous module")
        OBSERVED[log]=restored
        ;;
      "sudo: a password is required")
        OBSERVED[log]="password required"
        ;;
      *) ;;
    esac
  done

  return 0
}

# Works out which module is in place.
#
# - A new file number is what says it was replaced, as building the same
#   versions again could give the same bytes. Only the checksum says the old one
#   is back, as that's a copy with a number of its own.
#
# - So the same checksum under a new number is the old module only when it was
#   also seen, or logged, going back.
observe_module() {
  local checksum
  local -i was_restored=0

  if [[ ${#SWAP_TIMES} -gt 1 || ${OBSERVED[log]} == restored ]]; then
    was_restored=1
  fi

  checksum="$(checksum_of "${PAM_MODULE_PATH}")"
  DETAILS[module]="${checksum[1,SHORT_CHECKSUM_LENGTH]}"

  if [[ ${checksum} == none ]]; then
    OBSERVED[module]=missing
  elif [[ $(read_file_number) == "${BEFORE_NUMBER}" ]]; then
    OBSERVED[module]=untouched
  elif [[ ${checksum} == "${BEFORE_CHECKSUM}" && ${was_restored} == 1 ]]; then
    OBSERVED[module]=old
  else
    OBSERVED[module]=new
  fi

  return 0
}

# Works out how often the module was replaced, and when the old one came back.
observe_watch() {
  local -F elapsed

  OBSERVED[replaced]="${#SWAP_TIMES}"
  OBSERVED[fresh]=no
  OBSERVED[restored]=no

  # The swap follows the first approval, so it can only be later than that.
  if ((${#SWAP_TIMES} > 0 && \
    SWAP_TIMES[1] - SESSION_STARTED < FRESH_SECONDS)); then
    OBSERVED[fresh]=yes
  fi

  if ((${#SWAP_TIMES} < 2)); then
    return 0
  fi

  elapsed=$((SWAP_TIMES[2] - SWAP_TIMES[1]))
  DETAILS[restored]="$(printf '%.0f' "${elapsed}") seconds after the swap"
  OBSERVED[restored]="before the timeout"

  if ((elapsed >= CONFIRM_TIMEOUT - SEEN_LATE_SECONDS)); then
    OBSERVED[restored]="at the timeout"
  fi

  return 0
}

# Prints whether the tool's `status` warns about an unfinished install.
read_status_warning() {
  local status_text

  # It fails when it warns, which is what's being looked for.
  status_text="$("${TOOL_PATH}" status 2>&1 < /dev/null)"

  if [[ ${status_text} == *"${UNFINISHED_WARNING}"* ]]; then
    print -r -- "yes"
  else
    print -r -- "no"
  fi

  return 0
}

# Reads what the watcher saw into SWAP_TIMES and SWAP_NUMBERS, and whether the
# mark was there.
#
# - A restart can cut a line short, so one that isn't whole is skipped.
read_watch() {
  local mark number previous_number="${BEFORE_NUMBER}" seen_at
  local -a numbers=() times=()

  typeset -ga SWAP_NUMBERS=() SWAP_TIMES=()
  OBSERVED[mark]="not seen"

  if [[ ! -r ${WATCH_FILE} ]]; then
    return 0
  fi

  while IFS=' ' read -r seen_at number mark; do
    if [[ ${seen_at} != <->.<-> || ${number} != <-> ||
      ${mark} != (yes|no) ]]; then
      continue
    fi

    if [[ ${mark} == yes ]]; then
      OBSERVED[mark]=seen
    fi

    if [[ ${number} != "${previous_number}" ]]; then
      numbers+=("${number}")
      times+=("${seen_at}")
      previous_number="${number}"
    fi
  done < "${WATCH_FILE}"

  typeset -ga SWAP_NUMBERS=("${numbers[@]}") SWAP_TIMES=("${times[@]}")

  return 0
}
