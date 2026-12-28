# Verifies a built module before anything as privileged as sudo loads it.
#
# - Each check returns its own status, and reads its tool's output before
#   judging it, as an empty result from a failed tool looks like a clean one.

# A program that loads a module the way sudo would.
#
# - RTLD_NOW resolves every symbol immediately, as any failure should show now.
typeset -gr LOAD_TESTER_SOURCE='#include <dlfcn.h>
#include <stdio.h>

int main(int argc, char **argv) {
  void *handle = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
  if (handle == NULL) {
    fprintf(stderr, "%s\n", dlerror());
    return 1;
  }
  return dlsym(handle, "pam_sm_authenticate") == NULL;
}'

# Checks that a module is for this Mac's architecture.
verify_architecture() {
  if ((${#} != 1)); then
    fail "verify_architecture needs a module"

    return 1
  fi

  if [[ $(file -b "${1}") != *arm64* ]]; then
    fail "${1} isn't an arm64 module"

    return 1
  fi

  return 0
}

# Checks that a module exports what sudo calls.
verify_exports() {
  if ((${#} != 1)); then
    fail "verify_exports needs a module"

    return 1
  fi

  # nm lists exports with a leading underscore.
  if ! nm -gU "${1}" | grep ' _pam_sm_authenticate$' > /dev/null; then
    fail "${1} doesn't export pam_sm_authenticate"

    return 1
  fi

  return 0
}

# Checks that every library a module loads is one of macOS's own.
verify_libraries() {
  if ((${#} != 1)); then
    fail "verify_libraries needs a module"

    return 1
  fi

  local libraries
  local -a user_libraries

  if ! libraries="$(otool -L "${1}")"; then
    fail "couldn't list the libraries ${1} loads"

    return 1
  fi

  # Skip otool's first line, which names the module itself. The list is left
  # unquoted, so no match gives an empty one rather than one empty item.
  user_libraries=(${(f)"$(print -r -- "${libraries}" | tail -n +2 \
    | grep -v '^[[:space:]]*/usr/lib/')"})

  if ((${#user_libraries} > 0)); then
    fail "${1} loads libraries outside /usr/lib: ${user_libraries[*]}"

    return 1
  fi

  return 0
}

# Runs every check on a module, stopping at the first that fails.
#
# - It sets module_openssl and module_duo to the module's own versions, so it
#   must run in the main shell for a caller to read them.
verify_module() {
  if ((${#} != 1)); then
    fail "verify_module needs a module"

    return 1
  fi

  local verify_step

  # Order: it loads the module last, once nothing else is wrong with it.
  for verify_step in verify_architecture verify_libraries verify_paths \
    verify_versions verify_exports verify_module_loads; do
    if ! "${verify_step}" "${1}"; then
      return 1
    fi
  done

  return 0
}

# Loads a module in a small test program, as sudo would.
#
# - This catches a module that links but won't load, before it can break sudo.
verify_module_loads() {
  if ((${#} != 1)); then
    fail "verify_module_loads needs a module"

    return 1
  fi

  # Compile beside it, so the temporary files are removed with the build.
  local tester="${1:h}/load-tester"

  if ! print -r -- "${LOAD_TESTER_SOURCE}" | cc -x c -o "${tester}" -; then
    fail "couldn't compile the module load test"

    return 1
  fi

  # Run it, with no inherited settings that could change what loads.
  if ! env -i "${tester}" "${1}"; then
    fail "${1} doesn't load, so sudo couldn't load it either"

    return 1
  fi

  return 0
}

# Checks the paths built into a module.
#
# - None may point somewhere this user can write, as OpenSSL could load a config
#   from it, and a config can load code.
#
# - OpenSSL's config must come from the root-owned folder, not any default.
verify_paths() {
  if ((${#} != 1)); then
    fail "verify_paths needs a module"

    return 1
  fi

  local text
  local -a writable_paths

  if ! text="$(strings "${1}")"; then
    text=""
  fi

  if [[ -z ${text} ]]; then
    fail "couldn't read the text inside ${1}"

    return 1
  fi

  writable_paths=(${(f)"$(print -r -- "${text}" \
    | grep -E "${USER_PATHS_PATTERN}")"})

  if ((${#writable_paths} > 0)); then
    fail "${1} has user-writable paths built in: ${writable_paths[1]}"

    return 1
  fi

  # grep -q would stop reading early, which pipe_fail reports as a failure.
  if ! print -r -- "${text}" \
    | grep -F "OPENSSLDIR: \"${OPENSSL_DIRECTORY}\"" > /dev/null; then
    fail "${1}'s OpenSSL config isn't under ${OPENSSL_DIRECTORY}"

    return 1
  fi

  return 0
}

# Checks that a module holds the versions that were asked for.
verify_versions() {
  if ((${#} != 1)); then
    fail "verify_versions needs a module"

    return 1
  fi

  if ! read_module_versions "${1}"; then
    return 1
  fi

  if [[ ${module_openssl} != "${target_openssl}" ||
    ${module_duo} != "${target_duo}" ]]; then
    fail "${1} has OpenSSL ${module_openssl} and duo_unix ${module_duo}," \
      "not ${target_openssl} and ${target_duo}"

    return 1
  fi

  return 0
}
