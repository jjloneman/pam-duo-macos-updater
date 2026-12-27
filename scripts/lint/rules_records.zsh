# Rules about this repo's records.
#
# - The linter package sources this file, through `LOCAL_RULE_FILES` in
#   `zsh-lint.config.zsh`, and gives it `report` and `CURRENT_FILE`.
#
# - Globals here start with `REPO_`, as the package's own have plain names, and
#   a clash with a read-only one stops the run.

typeset -gr REPO_NEWLINE=$'\n'
typeset -gra REPO_OKF_FIELDS=(description generated status tags title type)

# Checks one record's frontmatter block and required fields.
check_record_frontmatter() {
  if ((${#} != 1)); then
    print -r -- "check_record_frontmatter needs a path" >&2

    return 2
  fi

  local field record_text

  record_text="$(< "${1}")"
  typeset -g CURRENT_FILE="${1}"

  if [[ ${record_text} != "---${REPO_NEWLINE}"*"${REPO_NEWLINE}---"* ]]; then
    report 1 okf_frontmatter "a record needs a frontmatter block"

    return 0
  fi

  record_text="${record_text#---${REPO_NEWLINE}}"
  record_text="${REPO_NEWLINE}${record_text%%${REPO_NEWLINE}---*}"

  for field in "${REPO_OKF_FIELDS[@]}"; do
    if [[ ${record_text} != *"${REPO_NEWLINE}${field}:"* ]]; then
      report 1 okf_frontmatter "the frontmatter needs ${field}"
    fi
  done

  return 0
}

# Requires a frontmatter block with the fields every record carries.
repo_rule_okf_frontmatter() {
  local record

  for record in docs/(decisions|playbooks|references)/*.md(N.); do
    if [[ ${record:t} != index.md ]]; then
      check_record_frontmatter "${record}"
    fi
  done

  return 0
}

# Requires an index.md in each bundle that lists every record in it.
repo_rule_okf_index() {
  local bundle index_text record

  for bundle in docs/(decisions|playbooks|references)(N/); do
    typeset -g CURRENT_FILE="${bundle}/index.md"

    if [[ ! -f ${bundle}/index.md ]]; then
      report 1 okf_index "a bundle needs an index.md"
      continue
    fi

    index_text="$(< "${bundle}/index.md")"

    for record in "${bundle}"/*.md(N.); do
      if [[ ${record:t} == index.md ]]; then
        continue
      fi

      if [[ ${index_text} != *"](${record:t})"* ]]; then
        report 1 okf_index "${record:t} isn't listed"
      fi
    done
  done

  return 0
}
