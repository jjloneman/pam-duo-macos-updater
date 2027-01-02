# What each case should show, and how an observation is judged against it.
#
# - Sourced by `scripts/real-tests.zsh`. This is the one list of expected
#   results, and docs/playbooks/real-tests.md says where each comes from.

# The checks in the order they're recorded, by the names EXPECTED uses.
typeset -gra CHECK_NAMES=(
  fresh exit helper log module replaced mark restored earlier leftovers pushes
  setting sudo
)

# What the record calls each check.
typeset -grA CHECK_LABELS=(
  earlier "Earlier install finished first"
  exit "Tool's exit status"
  fresh "An earlier approval was still fresh"
  helper "Helper's exit status"
  leftovers "Left behind"
  log "End of the build log"
  mark "Mark of an unfinished install"
  module "Module afterwards"
  pushes "Pushes from the install"
  replaced "Times the module was replaced"
  restored "Old module back"
  setting "sudo setting taken away"
  state "After the restart"
  sudo "sudo works afterwards"
  warning "status warns about it"
)

# What each case should show, as `<case>/<check>`. A check that isn't listed
# for a case isn't made.
typeset -gA EXPECTED=(
  approve/exit 0
  approve/helper 0
  approve/leftovers none
  approve/log proven
  approve/mark seen
  approve/module new
  approve/pushes 2
  approve/replaced 1
  approve/sudo yes

  build/exit 0
  build/leftovers none
  build/mark "not seen"
  build/module untouched
  build/pushes 0
  build/replaced 0

  # An approval from just before should change nothing about an install.
  cached-ticket/exit 0
  cached-ticket/fresh yes
  cached-ticket/helper 0
  cached-ticket/leftovers none
  cached-ticket/log proven
  cached-ticket/mark seen
  cached-ticket/module new
  cached-ticket/pushes 2
  cached-ticket/replaced 1
  cached-ticket/sudo yes

  close/leftovers none
  close/log restored
  close/mark seen
  close/module old
  close/pushes 2
  close/replaced 2
  close/restored "before the timeout"
  close/sudo yes

  deny/exit 1
  deny/helper 3
  deny/leftovers none
  deny/log restored
  deny/mark seen
  deny/module old
  deny/pushes "2 to 4"
  deny/replaced 2
  deny/restored "at the timeout"
  deny/sudo yes

  interrupt-before/exit 130
  interrupt-before/leftovers none
  interrupt-before/mark "not seen"
  interrupt-before/module untouched
  interrupt-before/pushes 1
  interrupt-before/replaced 0
  interrupt-before/sudo yes

  interrupt-restore/exit 130
  interrupt-restore/leftovers none
  interrupt-restore/log restored
  interrupt-restore/mark seen
  interrupt-restore/module old
  interrupt-restore/pushes 2
  interrupt-restore/replaced 2
  interrupt-restore/restored "before the timeout"
  interrupt-restore/sudo yes

  no-ticket/exit 1
  no-ticket/helper 1
  no-ticket/leftovers none
  no-ticket/log "password required"
  no-ticket/mark "not seen"
  no-ticket/module untouched
  no-ticket/pushes 1
  no-ticket/replaced 0
  no-ticket/setting yes
  no-ticket/sudo yes

  # The mark may be from before the restart, and the helper's two replacements
  # can come too close together to count, so neither is checked. Nor is the
  # module, as the one from before may be the unproven one.
  after-restart/exit 0
  after-restart/helper 0
  after-restart/leftovers none
  after-restart/log proven
  after-restart/pushes 2
  after-restart/sudo yes
)

# The most digits a counted observation may have, so none is too big to compare.
typeset -gri MOST_COUNT_DIGITS=3

# Sets what a case should show, for what's only known once it runs.
#
# - It takes the case, the check and the value. The formatter puts spaces
#   inside a subscript such as `a/b`, so the key is always a variable.
expect_result() {
  local key="${1}/${2}"

  EXPECTED[${key}]="${3}"

  return 0
}

# Prints what a case should show, or nothing if the check isn't made.
find_expected() {
  local key="${1}/${2}"

  print -r -- "${EXPECTED[${key}]-}"

  return 0
}

# Succeeds if an observation is what was expected.
#
# - It takes both. An expectation such as `2 to 4` is a range, which takes only
#   a whole number in it, and `this or that` takes either.
is_expected() {
  local expected="${1}" observed="${2}"

  if [[ ${expected} != <->" to "<-> ]]; then
    [[ " or ${expected} or " == *" or ${observed} or "* ]]

    return "$?"
  fi

  [[ ${observed} == <-> && ${#observed} -le ${MOST_COUNT_DIGITS} &&
    ${observed} -ge ${expected%% *} && ${observed} -le ${expected##* } ]]

  return "$?"
}
