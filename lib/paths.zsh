# Every path, address, limit and security setting the modules use.
#
# - Nothing here is read from the environment, except the home folder. Tests
#   replace this file instead.
#
# - The script keeps a few of its own, such as its PATH, so a sandbox copy of it
#   patches those too. docs/decisions/test-seam.md lists them.
#
# - The root-owned helper sources nothing, so it repeats the module's path, the
#   markers and OpenSSL's folder. A test checks that they match.

# The launchd job, which runs at CHECK_HOUR.
typeset -gr AGENT_LABEL="io.github.jjloneman.pam-duo-macos-updater-check"

# Where launchd reads that job's settings.
typeset -gr AGENT_PLIST="${HOME}/Library/LaunchAgents/${AGENT_LABEL}.plist"

# Give up on sending an alert after this long, as it's one small request.
typeset -gri ALERT_TIMEOUT_SECONDS=30

# The hour the daily check runs, after the 09:00 Homebrew job.
typeset -gri CHECK_HOUR=10

# Let the daily check wait this long for an update to end, as one normally takes
# about 5 minutes. docs/decisions/check-during-build.md has both limits.
typeset -gri CHECK_LOCK_WAIT_SECONDS=3600

# The only PATH a build sees, so nothing in Homebrew can affect it.
typeset -gr CLEAN_PATH="/usr/bin:/bin:/usr/sbin:/sbin"

# Root-only marker that the new module has been proven; anyone can see it.
typeset -gr CONFIRMED_FLAG="/var/run/pam-duo-macos-updater-confirmed"

# launchd's domain for agents in this user's login session.
typeset -gr DOMAIN="gui/${EUID}"

# Give up on a tarball after this long, which allows for a slow connection.
typeset -gri DOWNLOAD_TIMEOUT_SECONDS=600

# Where Duo publishes each tarball's checksum.
typeset -gr DUO_CHECKSUMS_URL="https://duo.com/docs/checksums"

# Where Duo's module reads its config, which only root can write.
typeset -gr DUO_CONFIG_DIRECTORY="/etc/duo"

# Where Duo publishes each tarball.
typeset -gr DUO_DOWNLOAD_URL="https://dl.duosecurity.com"

# Where Duo's build would install everything but the module.
typeset -gr DUO_PREFIX="/usr/local"

# Duo's repo on GitHub, which has its release dates.
typeset -gr DUO_REPO_URL="https://api.github.com/repos/duosecurity/duo_unix"

# Duo's releases on GitHub.
#
# Order: it's built from DUO_REPO_URL.
typeset -gr DUO_RELEASES_URL="${DUO_REPO_URL}/releases"

# The owner and mode the helper and its folder must have, so that only root can
# change what root runs.
typeset -gr HELPER_OWNER_MODE="root:755"

# The root-owned helper that sudo runs.
typeset -gr HELPER_PATH="/usr/local/libexec/pam-duo-macos-updater-root"

# The copy of the helper in this repo, found from this file's own real path.
typeset -gr HELPER_SOURCE="${0:A:h:h}/libexec/pam-duo-macos-updater-root"

# Keep this many build logs, so a failure can still be read later.
typeset -gri KEPT_BUILD_LOGS=5

# Wait this long to see whether another run holds the lock. With no wait at all,
# zsystem can't tell a lock that's held from a file it can't open.
typeset -gri LOCK_TEST_SECONDS=1

# Where launchd and the builds write their output.
typeset -gr LOG_DIR="${HOME}/Library/Logs/pam-duo-macos-updater"

# Give up on a web page or release list after this long, as they're small.
typeset -gri LOOKUP_TIMEOUT_SECONDS=60

# Read no more pages of releases than this. OpenSSL's filled 4 in January 2027,
# so reaching it means something is wrong.
typeset -gri MAX_RELEASE_PAGES=20

# A build needs well under this much space, but a full disk fails confusingly.
typeset -gri MIN_FREE_GB=2

# How long a release must have been public before it may be installed.
typeset -gri MORATORIUM_DAYS=7

# Try a request again this many times, which gets past a brief network problem.
typeset -gri NETWORK_RETRIES=3

# The public server that alerts go through.
typeset -gr NTFY_URL="https://ntfy.sh"

# Where the module's OpenSSL reads its config, which only root can write.
typeset -gr OPENSSL_DIRECTORY="/etc/duo/ssl"

# Where the module's OpenSSL is built to live, though only its libraries are
# used, linked into the module.
typeset -gr OPENSSL_PREFIX="/usr/local/duo-openssl"

# OpenSSL's repo on GitHub, whose release data includes each checksum.
typeset -gr OPENSSL_REPO_URL="https://api.github.com/repos/openssl/openssl"

# OpenSSL's releases on GitHub.
#
# Order: it's built from OPENSSL_REPO_URL.
typeset -gr OPENSSL_RELEASES_URL="${OPENSSL_REPO_URL}/releases"

# Only take fixes from this long-term-support series, so a new major version
# can't break the build.
typeset -gr OPENSSL_SERIES="3.5"

# OpenSSL's pages on GitHub.
typeset -gr OPENSSL_SITE_URL="https://github.com/openssl/openssl"

# Where OpenSSL publishes each tarball.
#
# Order: it's built from OPENSSL_SITE_URL.
typeset -gr OPENSSL_DOWNLOAD_URL="${OPENSSL_SITE_URL}/releases/download"

# When OPENSSL_SERIES stops getting fixes.
typeset -gr OPENSSL_SUPPORT_ENDS="2030-04-08"

# Fail `auto` and `status` this long before OPENSSL_SUPPORT_ENDS.
typeset -gri OPENSSL_SUPPORT_FAILURE_DAYS=30

# Warn this long before OPENSSL_SUPPORT_ENDS.
typeset -gri OPENSSL_SUPPORT_WARNING_DAYS=180

# Where Duo's build would install the module.
typeset -gr PAM_DIRECTORY="/usr/local/lib/pam"

# The installed module.
typeset -gr PAM_MODULE_PATH="/usr/local/lib/pam/pam_duo.so"

# Repeat an unresolved alert this often when the daily check itself is failing.
#
# - Each duration is assigned, then made read-only, as `typeset -gr x=$(...)`
#   reports success even when the command inside fails.
if ! REALERT_FAILURE_SECONDS="$(to_seconds hours=20)"; then
  return 1
fi

typeset -gr REALERT_FAILURE_SECONDS

# Repeat any other unresolved alert this often.
if ! REALERT_SECONDS="$(to_seconds days=7)"; then
  return 1
fi

typeset -gr REALERT_SECONDS

# The most releases GitHub lists on one page.
typeset -gri RELEASES_PER_PAGE=100

# Show this much of a build's log when a step fails, to fit a compiler error.
typeset -gri SHOWN_BUILD_LOG_LINES=20

# Show this much of the daily job's log, as a quiet run adds only two lines.
typeset -gri SHOWN_CHECK_LOG_LINES=5

# Show this much of an install's log when it fails, as the helper says little.
typeset -gri SHOWN_INSTALL_LOG_LINES=5

# Treat the daily job as broken after this long without a success.
if ! STALE_CHECK_SECONDS="$(to_seconds days=3)"; then
  return 1
fi

typeset -gr STALE_CHECK_SECONDS

# Where the script keeps what it remembers, and builds.
typeset -gr STATE_DIR="${HOME}/.local/state/pam-duo-macos-updater"

# The lock that keeps an update and the daily check from running at once.
#
# - Nothing may delete it, or open it again while it's held, as either one lets
#   a second run take the lock.
#
# Order: it's built from STATE_DIR.
typeset -gr BUILD_LOCK_FILE="${STATE_DIR}/lock"

# What sudo asks for on every Mac, which updating macOS replaces.
typeset -gr SUDO_CONFIG_FILE="/etc/pam.d/sudo"

# What sudo also asks for on this Mac, which updating macOS keeps.
typeset -gr SUDO_LOCAL_CONFIG_FILE="/etc/pam.d/sudo_local"

# Wait this long for the helper to swap the module before checking on it.
typeset -gri SWAP_WAIT_SECONDS=30

# Root-only marker that a swap is under way; anyone can see it.
#
# - It's beside the module, as macOS empties /var/run when it restarts, and a
#   lost marker would hide a module that was never proven.
#
# Order: it's built from PAM_MODULE_PATH.
typeset -gr SWAPPED_FLAG="${PAM_MODULE_PATH}.swapped"

# The ntfy topic, one line. Required: without it, alerts would silently go
# nowhere.
typeset -gr TOPIC_FILE="${HOME}/.config/pam-duo-macos-updater/ntfy-topic"

# Apple's Touch ID module, as it's named on disk.
typeset -gr TOUCH_ID_MODULE_PATH="/usr/lib/pam/pam_tid.so.2"

# Let an update wait this long for a check, or another update, to end.
typeset -gri UPDATE_LOCK_WAIT_SECONDS=300

# Text in a module that shows a path this user could write, as a grep -E
# pattern.
typeset -gr USER_PATHS_PATTERN="/opt/homebrew|/Users/|duo-build|Cellar|\
/usr/local/Homebrew"
