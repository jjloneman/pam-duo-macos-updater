# The smallest number that counts as big.
typeset -gr BIG_FROM=5

# Succeeds if a number is big.
is_big() {
  # No test passes two arguments.
  if ((${#} != 1)); then
    return 2
  fi

  if ((${1} >= BIG_FROM)); then
    return 0
  fi

  return 1
}

# Succeeds if a number is even, looking twice.
is_even() {
  if ((${1} % 2 == 0)); then
    return 0
  fi

  if ((${1} % 2 == 0)); then
    return 0
  fi

  return 1
}
