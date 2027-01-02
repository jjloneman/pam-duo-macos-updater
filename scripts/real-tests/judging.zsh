# Judges what a case did, asking for what only the person saw.
#
# - Sourced by `scripts/real-tests.zsh`.

# The most pushes that can be answered.
#
# - An install sends 4 at most, as Duo asks up to 3 times for the second
#   approval, so this leaves room to say that too many came.
typeset -gri MOST_PUSHES=6

# Asks for what only the person saw, and judges that too.
#
# - The sudo setting goes first, so the check of sudo is of the usual one.
ask_and_judge() {
  local case_name="${1}" prompts
  local -i failed=0

  if [[ ${case_name} == deny ]]; then
    ask_choice "What is \`prompts\` in Duo's config? 3 if it isn't set." 1 2 3
    prompts="${ANSWER}"
    expect_result deny pushes "2 to $((prompts + 1))"
    DETAILS[pushes]="prompts = ${prompts}"
  fi

  ask_choice "How many pushes did the install send?" {0..${MOST_PUSHES}}
  OBSERVED[pushes]="${ANSWER}"

  if ! judge "${case_name}" pushes; then
    failed=1
  fi

  if [[ ${case_name} == no-ticket ]]; then
    if ! judge_setting; then
      failed=1
    fi
  fi

  if [[ -n $(find_expected "${case_name}" sudo) ]]; then
    explain_sudo_check
    OBSERVED[sudo]=no

    if ask_yes "Did it print \"exit 0\", after 1 push?"; then
      OBSERVED[sudo]=yes
    fi

    if ! judge "${case_name}" sudo; then
      failed=1
    fi
  fi

  return "${failed}"
}

# Judges each check that's named, and returns 1 if any doesn't match.
#
# - It takes the case, then the checks. One the case doesn't expect anything of
#   is left out.
judge() {
  local case_name="${1}" check expected
  local -i failed=0

  shift

  for check in "$@"; do
    expected="$(find_expected "${case_name}" "${check}")"

    if [[ -z ${expected} ]]; then
      continue
    fi

    if ! add_result "${check}" "${expected}" "${OBSERVED[${check}]:-not seen}" \
      "${DETAILS[${check}]:-}"; then
      failed=1
    fi
  done

  return "${failed}"
}

# Asks whether the sudo setting is gone, and judges that.
judge_setting() {
  OBSERVED[setting]=no

  if ask_setting_removed; then
    OBSERVED[setting]=yes
  fi

  judge no-ticket setting

  return "$?"
}
