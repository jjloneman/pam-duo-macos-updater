# What the update tests share: stand-ins for every other module, which print
# their names, so a test's output is the order things ran in.
#
# - Source this after test/module_helpers.zsh and the modules themselves.

# Stands in for `lib/build.zsh`.
build_module() {
  print -r -- "build ${1}"
  succeeds build_module

  return "$?"
}

# Stands in for `lib/releases.zsh`.
choose_targets() {
  print_step choose_targets

  return "$?"
}

# Stands in for the clock, and for the dates in the log.
date() {
  if [[ ${1} == +%s ]]; then
    print -r -- "${FAKE_NOW}"

    return 0
  fi

  print -r -- "today"

  return 0
}

# Stands in for `lib/releases.zsh`.
describe_targets() {
  print -r -- "targets"

  return 0
}

# Stands in for `lib/install.zsh`.
install_module() {
  print -r -- "install ${1} ${2}"
  succeeds install_module

  return "$?"
}

# Stands in for `lib/standing_problems.zsh`.
is_duo_expected() {
  succeeds is_duo_expected

  return "$?"
}

# Stands in for `lib/helper.zsh`.
is_helper_current() {
  print_step is_helper_current

  return "$?"
}

# Stands in for `lib/terminal.zsh`.
is_terminal_attached() {
  print_step is_terminal_attached

  return "$?"
}

# Stands in for `lib/touch_id.zsh`.
is_touch_id_kept_out() {
  print_step is_touch_id_kept_out

  return "$?"
}

# Stands in for `lib/releases.zsh`.
is_update_ready() {
  succeeds is_update_ready

  return "$?"
}

# Stands in for `lib/releases.zsh`.
load_installed_versions() {
  print_step load_installed_versions

  return "$?"
}

# Stands in for `lib/releases.zsh`, printing the cutoff it was given.
load_release_state() {
  print -r -- "load ${1}"
  succeeds load_release_state

  return "$?"
}

# Stands in for `lib/releases.zsh`.
moratorium_cutoff() {
  print -r -- "12345"

  return 0
}

# Stands in for `lib/build.zsh`.
name_build_log() {
  print -r -- "/log"

  return 0
}

# Stands in for `lib/build.zsh`.
preflight() {
  print_step preflight

  return "$?"
}

# Prints a step's name, and fails if the test named it.
print_step() {
  print -r -- "${1}"
  succeeds "${1}"

  return "$?"
}

# Stands in for `lib/reports.zsh`.
report_held_releases() {
  print -r -- "held releases"

  return 0
}

# Stands in for `lib/standing_problems.zsh`.
report_local_problems() {
  print_step report_local_problems

  return "$?"
}

# Stands in for the script's own lock, printing how long it would wait.
#
# - A test can set OTHER_RUN to `installs`, for another run that installs the
#   release while this one waits.
take_lock() {
  print -r -- "take_lock ${1:-with no limit}"

  if [[ ${OTHER_RUN:-} == installs ]]; then
    typeset -ga FAILING=("${FAILING[@]}" is_update_ready)
  fi

  succeeds take_lock

  return "$?"
}

# Stands in for `lib/standing_problems.zsh`.
warn_if_release_removed() {
  print_step warn_if_release_removed

  return "$?"
}
