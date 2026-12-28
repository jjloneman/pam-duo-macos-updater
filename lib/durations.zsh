# Turns durations written in words into seconds.
#
# - `lib/paths.zsh` calls this while it loads, so this must be sourced first.

# The longest value accepted, in digits. Even that many weeks fits in zsh's
# 64-bit whole numbers.
typeset -gri MAX_VALUE_DIGITS=12

# How many seconds each unit lasts.
typeset -grA SECONDS_PER_UNIT=(
  days 86400
  hours 3600
  minutes 60
  seconds 1
  weeks 604800
)

# Prints a duration in seconds, from words like `days=7 hours=12`, the way
# toMs takes `{ days: 7, hours: 12 }` in the owner's TypeScript repos.
#
# - Units are weeks, days, hours, minutes and seconds, each a whole number.
#
# - An unknown unit, a value that isn't a whole number, or no words at all
#   fails, rather than counting as nothing.
to_seconds() {
  if ((${#} == 0)); then
    print -r -u2 -- "to_seconds needs a unit, like days=7"

    return 2
  fi

  local unit unit_value unit_word
  local -i total=0

  for unit_word in "$@"; do
    unit="${unit_word%%=*}"
    unit_value="${unit_word#*=}"

    # Checked before any arithmetic, where a value could run a command.
    if [[ ${unit_value} != <-> ||
      ${#unit_value} -gt ${MAX_VALUE_DIGITS} ]]; then
      print -r -u2 -- "to_seconds: not a whole number: ${unit_word}"

      return 2
    fi

    if [[ -z ${SECONDS_PER_UNIT[${unit}]:-} ]]; then
      print -r -u2 -- "to_seconds: unknown unit: ${unit_word}"

      return 2
    fi

    total=$((total + unit_value * ${SECONDS_PER_UNIT[${unit}]}))
  done

  print -r -- "${total}"

  return 0
}
