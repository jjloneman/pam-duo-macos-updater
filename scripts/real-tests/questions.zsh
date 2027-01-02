# Asks the person at the terminal what this script can't see for itself.
#
# - Sourced by `scripts/real-tests.zsh`. Every answer is picked from a list, so
#   nothing typed here can put a name or a key in the record.
#
# - Each question must be asked in the main shell, never in `$( )`, as it ends
#   the script when nobody is there to answer.

# The latest answer.
typeset -g ANSWER=""

# Asks a question until it gets one of the allowed answers, and sets ANSWER.
#
# - It takes the question, then each answer.
ask_choice() {
  local question="${1}"

  shift

  while true; do
    read_answer "${question} [${(j:/:)@}] "

    if [[ -n ${ANSWER} && ${argv[(Ie)${ANSWER}]} -gt 0 ]]; then
      return 0
    fi

    print -r -- "Please type one of: ${(j:, :)@}"
  done
}

# Asks a yes or no question, and succeeds on a yes.
ask_yes() {
  ask_choice "${1}" y n

  [[ ${ANSWER} == y ]]

  return "$?"
}

# Waits for Return.
pause() {
  read_answer "${1} "

  return 0
}

# Prints a question, and sets ANSWER to the line typed after it.
#
# - It first drops anything typed before the question was there to answer.
#
# - With no terminal left to read, it ends the script.
read_answer() {
  local answer="" dropped

  while IFS= read -r -t 0 dropped; do
    continue
  done

  print -rn -- "${1}"

  if ! IFS= read -r answer; then
    print -r -- ""
    fail "no answer came, so this stopped"
    exit 1
  fi

  typeset -g ANSWER="${answer}"

  return 0
}
