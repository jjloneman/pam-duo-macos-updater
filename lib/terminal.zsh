# Checks for a person at a terminal, who has to be there to approve an install.

# Succeeds if this script is reading from a terminal.
is_terminal_attached() {
  if [[ -t 0 ]]; then
    return 0
  fi

  return 1
}
