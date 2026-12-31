# Release lists as GitHub sends them, for the tests that read one.
#
# - Source this after test/module_helpers.zsh, whose FAKE_NOW dates them.

# How long a day lasts, in seconds.
typeset -gri DAY_SECONDS=86400

# Prints a releases list, from words like `openssl-3.5.9@40`, the days since
# each was published, with `@40@draft` or `@40@prerelease` for one that isn't
# a full release.
releases_json() {
  local published release_flag release_word
  local -a release_parts releases

  for release_word in "$@"; do
    release_parts=("${(@s:@:)release_word}")
    published="$(command date -u -r \
      "$((FAKE_NOW - release_parts[2] * DAY_SECONDS))" +%FT%TZ)"
    release_flag="${release_parts[3]:-latest}"
    releases+=('{"tag_name":"'"${release_parts[1]}"'","published_at":"'"\
${published}"'","draft":false,"prerelease":false,"'"${release_flag}"'":true}')
  done

  print -r -- "[${(j:,:)releases}]"

  return 0
}
