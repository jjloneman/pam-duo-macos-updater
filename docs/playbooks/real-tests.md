---
type: Playbook
title: "Run the real tests"
description:
  "The owner's step-by-step runs with real root, real Duo pushes and real
  launchd, each with what it should print, what counts as a pass and how to undo
  it."
tags:
  - duo
  - install-helper
  - launchd
  - manual-test
  - proof
  - recovery
  - rollback
  - sudo
  - touch-id
  - undo
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2027-01-02T16:28:11Z" }
verified:
  - { by: "human:jjloneman", at: "2027-01-02T11:35:24Z" }
  - { by: "human:jjloneman", at: "2027-01-02T12:35:34Z" }
  - { by: "human:jjloneman", at: "2027-01-02T15:29:41Z" }
  - { by: "human:jjloneman", at: "2027-01-02T17:02:49Z" }
sources:
  - id: daily-check
    resource: ../../lib/daily_check.zsh
    title: The daily check and its alerts
  - id: expectations
    resource: ../../scripts/real-tests/expectations.zsh
    title: What the script expects of each case
  - id: helper
    resource: ../../libexec/pam-duo-macos-updater-root
    title: The root-owned helper
  - id: helper-install
    resource: ../../lib/helper.zsh
    title: The helper's install and its checks
  - id: install
    resource: ../../lib/install.zsh
    title: The install and its two approvals
  - id: launchd
    resource: ../../lib/launchd.zsh
    title: The daily job
  - id: script
    resource: ../../scripts/real-tests.zsh
    title: The script for the builds and installs
---

# Run the real tests

The repo's own tests use stand-ins for root, `sudo`, Duo and launchd. These runs
use the real ones, on a Mac where Duo already approves `sudo`. Only a person can
do them: they need your phone, and they change what `sudo` loads.

- **These aren't setup steps.** They assume a working module at
  `/usr/local/lib/pam/pam_duo.so`.
- **They don't switch you over.** If something else keeps your module updated
  today, it stays in place. Replacing it is a separate job, for after every step
  passes.
- **Nobody has run this playbook or its script yet,** as of 2027-01-02.
  [What was checked](#what-was-checked) says where each expected result comes
  from.
- **Plan on about an hour,** plus a look after 10:00 the next day (a guess, not
  timed).

## Rules for the whole run

- **Run one command at a time,** and stop at the first result that doesn't
  match. Go to [If something goes wrong](#if-something-goes-wrong).
- **Write each result down before the next step.** Only the 5 newest build logs
  are kept. The [results table](#record-the-results) has a row for each step.
- **Count every push,** and deny any you didn't just cause.
- **Don't run anything else that installs the module** until you've finished. It
  would share the same backup file, and wouldn't know a test was under way.
- **Stay clear of 10:00,** when the daily check runs, except in step 11.
- **Don't let the Mac restart or lose power during steps 7 to 9.** Step 10
  restarts it on purpose.

## The script for the builds and installs

`scripts/real-tests.zsh` can take over step 4 and steps 7 to 10, and adds four
cases that have no step here ([#66]). It tells you what to do, checks the result
itself, and writes it down.[^script] Every step below still works by hand.

**Run it in the main window, after step 6,** with the root window open as in
[Get your ways back ready](#get-your-ways-back-ready):

```sh
~/pam-duo-real-tests/scripts/real-tests.zsh
```

It offers each case in turn. To run only some, name them, such as
`real-tests.zsh deny close`.

| Case                | Step | What a pass is                                                                       |
| :------------------ | :--- | :----------------------------------------------------------------------------------- |
| `cached-ticket`     | New  | You approved a push just before, and the install still sends 2 of its own            |
| `build`             | 4    | It builds, and installs nothing                                                      |
| `approve`           | 7    | 2 pushes, and the new module stays                                                   |
| `deny`              | 8    | The old module is back after about 3 minutes                                         |
| `no-ticket`         | New  | `sudo` keeps no approval, so the install gives up before it replaces anything        |
| `interrupt-before`  | New  | Ctrl-C during the first push ends the install, and nothing is replaced               |
| `interrupt-restore` | New  | Ctrl-C twice during the second push, and the old module is back before 3 minutes     |
| `close`             | 9    | The old module is back before 3 minutes                                              |
| `restart`           | 10   | After the restart, `real-tests.zsh after-restart` finishes it, with one more install |

- **It never runs `sudo` itself.** The install asks for its own approvals, and
  you type anything else that needs root.
- **Before each case** it prints how to undo it, and waits for Return.
- **It won't start** without a terminal, or with something left behind by an
  earlier install. For an install, it also needs the helper, the spare copy of
  the module, and your word that the root window is open.
- **It stops at the first result that doesn't match,** as you should by hand. Go
  to [If something goes wrong](#if-something-goes-wrong).
- **Before `after-restart`,**
  [get your ways back ready](#get-your-ways-back-ready) again, but skip its item
  3, or you might replace the good copy with the unproven module.
- **If `after-restart` finds the new module without the mark,** it installs
  nothing, and no other case starts.
  [Put the old module back](#put-the-old-module-back), then run `after-restart`
  again. It passes only if the first try after the restart matched.
- **If the install in `after-restart` proves nothing,** such as after a missed
  push, it offers to keep the case, so you can run `after-restart` again without
  another restart.
- **`close` and `interrupt-restore` may fail until [#28] is fixed.** A pass of
  `interrupt-restore` doesn't settle it, as the second Ctrl-C has to land within
  milliseconds.
- **`no-ticket` has you add a `sudo` setting,** and take it away again. If the
  script ends before you have, run this in the **root** window, or every later
  install will fail:

  ```sh
  rm -f /etc/sudoers.d/pam-duo-real-tests
  ```

**Still by hand:** steps 1 to 3, 5, 6, 11 and 12, and step 7's daily check that
waits for the install.

**The results** go in a file for each run, in
`~/.local/state/pam-duo-macos-updater/real-tests`. It holds only versions,
numbers, short checksums and fixed words, so you can post it as it is. Use the
[results table](#record-the-results) for the steps done by hand.

## Part 1: nothing is replaced

Steps 1 to 5 never touch the installed module or the helper, so you can do them
any time.

### Step 1: get a copy nothing else will change

The launchd job and the helper are both read from this folder, so it has to stay
still until you finish.

```sh
git clone https://github.com/jjloneman/pam-duo-macos-updater.git ~/pam-duo-real-tests
```

Note the commit:

```sh
git -C ~/pam-duo-real-tests rev-parse --short HEAD
```

And the versions of macOS, `sudo` and zsh:

```sh
sw_vers -productVersion
```

```sh
sudo -V | head -1
```

```sh
/bin/zsh --version
```

**Undo:** delete the folder, but only after step 12 has removed the daily job.

### Step 2: approve and deny a plain `sudo`

Forget any earlier approval, which would otherwise let `sudo` through with no
push:

```sh
sudo -k
```

```sh
sudo /usr/bin/true
```

If a Touch ID window appears, cancel it. **Approve** the push. It should end
with no error and no password prompt.

Now do the same two commands again, and **deny** the push.

**Pass:** the approval takes 1 push. The denial leads to a `Password:` prompt,
which you leave with Ctrl-C. Note how many pushes the denial sent: 1 if Duo's
`prompts` setting is 1, and up to 3 if it isn't set.

**Undo:** nothing to undo.

### Step 3: check that Touch ID stays out

The second approval of an install must come from Duo. On macOS 26 and later,
Apple's Touch ID module should stay out of it by itself
([why](../decisions/two-approvals.md#touch-id)). This checks that without
installing anything.

Skip it if this Mac has no Touch ID sensor, and record "not run: no sensor".

1. In System Settings, under **Touch ID & Password**, add a fingerprint if there
   isn't one.

2. First show that Touch ID does work for a plain `sudo`:

   ```sh
   sudo -k
   ```

   ```sh
   sudo /usr/bin/true
   ```

   A Touch ID window should appear. Use your finger. No push should arrive.

   If no window appears, record "not run: Touch ID isn't used for `sudo`" and go
   to step 4, as the rest would prove nothing.

3. Now ask the way an install does. Forget that approval first:

   ```sh
   sudo -k
   ```

   ```sh
   SUDO_ASKPASS=/usr/bin/false sudo -A /usr/bin/true
   echo "exit $?"
   ```

   While the push waits, rest your finger on the sensor. Then **deny** the push.

**Pass:** no Touch ID window, a push arrives, and it prints `exit 1`.

**If it prints `exit 0`, or a Touch ID window appears,** stop, and don't go on
to Part 2. A fingerprint could approve a broken module.

**Undo:** remove the fingerprint again if you added it only for this. If you
keep it, cancel the Touch ID window wherever a later step says to approve a
push.

### Step 4: build a module without installing it

```sh
~/pam-duo-real-tests/bin/pam-duo-macos-updater build --reinstall
echo "exit $?"
```

It takes about a minute, and prints:

```text
Ready: OpenSSL 3.5.10 -> 3.5.10, duo_unix 2.5.0 -> 2.5.0. Build log: ...
Downloading OpenSSL 3.5.10...
Downloading duo_unix 2.5.0...
Building OpenSSL, which takes about a minute...
Building duo_unix...
Verifying the module...
Built and verified. Nothing was installed.
exit 0
```

Your versions may be newer. If the two in a pair differ, a release is ready, and
step 7 will install it rather than rebuild the same one.

**Pass:** the last two lines are as above.

**Undo:** nothing to undo. It leaves only a log, and an empty lock file in
`~/.local/state/pam-duo-macos-updater`.

### Step 5: run the daily job, and get a real alert

The helper isn't installed yet, and the daily check reports that. So this also
proves that an alert reaches your phone.

1. Make the folder for your ntfy topic:

   ```sh
   mkdir -p -m 700 ~/.config/pam-duo-macos-updater
   ```

2. Put the topic in this file, on one line. Typing it in an editor keeps it out
   of your shell's history:

   ```sh
   nano ~/.config/pam-duo-macos-updater/ntfy-topic
   ```

   ```sh
   chmod 600 ~/.config/pam-duo-macos-updater/ntfy-topic
   ```

3. Load the job:

   ```sh
   ~/pam-duo-real-tests/bin/pam-duo-macos-updater install
   ```

   It prints `Installed io.github.jjloneman.pam-duo-macos-updater-check`, then
   how to see its status.

4. Have launchd run it now:

   ```sh
   launchctl kickstart gui/$(id -u)/io.github.jjloneman.pam-duo-macos-updater-check
   ```

5. Wait 10 seconds, then read what it logged:

   ```sh
   tail -n 10 ~/Library/Logs/pam-duo-macos-updater/check.log
   ```

   The newest lines should run from `check starting`, through
   `alert helper-problem: /usr/local/libexec/pam-duo-macos-updater-root is missing`,
   to `check finished`.

6. Ask launchd how it went:

   ```sh
   launchctl print gui/$(id -u)/io.github.jjloneman.pam-duo-macos-updater-check | grep -E '^.(state|runs|last exit code) ='
   ```

**Pass:** the alert, titled "Duo sudo module", reaches your phone, the log ends
with `check finished`, and launchd prints:

```text
state = not running
runs = 1
last exit code = 0
```

- On a repeat with the helper already installed, there's no alert to expect.
  Without it, each run logs the alert, but it reaches your phone at most once
  every 7 days.
- The job stays loaded until step 12, and runs at 10:00 each day. If you stop
  here to wait for Part 2, expect the helper alert again every 7 days. To stop
  that, use the undo below, and load the job again before step 7.
- If another tool has a daily job for the same module, both keep running. A
  release that's ready then alerts twice.

**Undo:** the two commands under [step 12](#step-12-clean-up) that remove the
job.

## Part 2: the module is replaced

Steps 6 to 10 test the root-owned helper, so they're worth doing on a version of
it you mean to keep.

- **As of 2027-01-02, wait for [#24] first.** It makes the helper notice an
  install that a power cut interrupted. Without it, a power cut in steps 7 to 9
  would leave an untested module in place, with no warning.
- **Don't wait for [#28] and [#36],** the helper's other open fixes. Each one
  means [repeating some steps](#when-to-run-them-again).

If the repo has moved on since step 1, update the copy, and note the new commit:

```sh
git -C ~/pam-duo-real-tests pull --ff-only
```

```sh
git -C ~/pam-duo-real-tests rev-parse --short HEAD
```

### Get your ways back ready

Do this each time you start or come back to Part 2. Use three Terminal windows:

- **Main:** where the installs run.
- **Root:** a root shell, which still works if `sudo` breaks. Don't close it or
  quit Terminal until step 10 or 12 says to.
- **Watch:** for looking on.

1. In the **root** window, open the shell, and **approve** its 1 push. `-f` and
   the second line keep files and programs your user can change out of it:

   ```sh
   sudo /bin/zsh -f
   ```

   ```sh
   path=(/usr/bin /bin /usr/sbin /sbin)
   ```

2. In the **root** window, read the three Duo settings that matter here. This
   can't show your keys:

   ```sh
   grep -E '^(failmode|autopush|prompts)[[:space:]]*=' /etc/duo/pam_duo.conf
   ```

   It must show `failmode = secure` and `autopush = yes`. Without `autopush` no
   second push can arrive ([why](../decisions/autopush.md)). Note `prompts` too,
   or that it's missing, which means 3.

3. In the **root** window, keep a copy of the module that works now. Each
   install overwrites the tool's own backup, so that one won't do:

   ```sh
   cp -p /usr/local/lib/pam/pam_duo.so /usr/local/lib/pam/pam_duo.so.before-tests
   ```

   ```sh
   cmp /usr/local/lib/pam/pam_duo.so /usr/local/lib/pam/pam_duo.so.before-tests && echo same
   ```

   It prints `same`. When you come back after a failed step or step 10's
   restart, skip this, or you'd replace the good copy.

4. In the **main** window, check that you can still become root without `sudo`.
   This asks for your password in a window of its own:

   ```sh
   osascript -e 'do shell script "/usr/bin/id -u" with administrator privileges'
   ```

   It prints `0`. If it doesn't, don't go on: the root window would be your only
   way back.

### Step 6: install the helper

1. Read the file that will run as root. A first install shows no diff, so this
   is the review:

   ```sh
   less ~/pam-duo-real-tests/libexec/pam-duo-macos-updater-root
   ```

2. Note the checksum of what you read:

   ```sh
   shasum -a 256 ~/pam-duo-real-tests/libexec/pam-duo-macos-updater-root
   ```

3. Forget any earlier approval, which would install it with no push ([#30]):

   ```sh
   sudo -k
   ```

   ```sh
   ~/pam-duo-real-tests/bin/pam-duo-macos-updater install-helper
   ```

   **Approve** the push. It prints
   `Installed /usr/local/libexec/pam-duo-macos-updater-root.`

4. Compare the installed copy with the checksum you noted:

   ```sh
   shasum -a 256 /usr/local/libexec/pam-duo-macos-updater-root
   ```

   ```sh
   stat -f '%Su:%Sg:%Lp' /usr/local/libexec/pam-duo-macos-updater-root
   ```

**Pass:** 1 push, the same checksum, and `root:wheel:755`.

**Undo,** in the **root** window:

```sh
rm /usr/local/libexec/pam-duo-macos-updater-root
```

### Step 7: approve an install, with a daily check waiting on it

Read all of this step first: the middle part has to be done within a minute or
so, before the push expires.

1. In the **watch** window, type this but don't press Return yet:

   ```sh
   launchctl kickstart gui/$(id -u)/io.github.jjloneman.pam-duo-macos-updater-check
   ```

2. In the **main** window:

   ```sh
   ~/pam-duo-real-tests/bin/pam-duo-macos-updater rebuild --reinstall
   echo "exit $?"
   ```

3. After the build, it prints
   `Approve this Duo push to install the new module:`. **Approve** it.

4. It then prints `Approve this second push to prove the new module works:`.
   **Before you approve,** press Return in the **watch** window. Then
   **approve** the second push.

5. The **main** window ends with `installed OpenSSL ... and duo_unix ...`, then
   `exit 0`. Read the end of the build log:

   ```sh
   tail -n 1 ~/Library/Logs/pam-duo-macos-updater/build-*.log(om[1])
   ```

   It says `proven after`, then how many seconds it took.

6. Wait 10 seconds for the check to finish, then read what it did:

   ```sh
   tail -n 10 ~/Library/Logs/pam-duo-macos-updater/check.log
   ```

7. Do [the check after each install](#the-check-after-each-install), and note
   the checksum it prints.

**Pass,** all of:

- 2 pushes in all.
- `exit 0`, and `proven after` in the build log.
- In `check.log`, this check's lines are `check starting`, then
  `waiting up to 3600 seconds for another run to finish`, then `check finished`,
  stamped no earlier than the main window's `installed` line. None of them says
  `alert`. With no `waiting` line, the check started too late to prove anything,
  so repeat the step.

**Undo:** [Put the old module back](#put-the-old-module-back).

### Step 8: deny an install, and see it rolled back

1. In the **watch** window, start this. It prints a line each time the module's
   file is replaced:

   ```sh
   last=
   while sleep 1; do
     now=$(stat -f %i /usr/local/lib/pam/pam_duo.so)
     if [[ $now != $last ]]; then
       echo "$(date +%T) $now"
       last=$now
     fi
   done
   ```

2. In the **main** window:

   ```sh
   ~/pam-duo-real-tests/bin/pam-duo-macos-updater rebuild --reinstall
   echo "exit $?"
   ```

3. **Approve** the first push, and **deny** the second. If it's sent again, deny
   it each time, and count.

   `sudo` then says a password is required, and the script prints
   `approval failed; waiting for the rollback`. Both are expected.

   While it waits, look at the mark of an unfinished install from the **root**
   window:

   ```sh
   /bin/ls -l /usr/local/lib/pam/pam_duo.so.swapped
   ```

   It should be there, starting with `-rw-r--r--`. If it isn't, the helper you
   installed doesn't have [#24], so skip step 10.

4. Leave everything alone for 3 minutes. The **main** window then ends with:

   ```text
   pam-duo-macos-updater: no Duo approval arrived, so the old module was restored
   ...
   restored the previous module
   exit 1
   ```

5. Stop the **watch** window's loop with Ctrl-C.

6. Do [the check after each install](#the-check-after-each-install).

**Pass,** all of:

- 2 pushes if `prompts` is 1, and up to 4 if it isn't set.
- The lines above, and `exit 1`.
- The **watch** window printed a first line, one when the new module went in,
  and one about 3 minutes later when the old one came back. Without all three,
  nothing was swapped and nothing was proven.
- The checksum is the last one you noted before this step.
- The mark was there during the wait, and is gone in the check after it.

**Undo:** the rollback is the undo. If it didn't happen,
[put the old module back](#put-the-old-module-back).

### Step 9: close the terminal during the proof

**This one may fail, for a known reason.** Closing a window can send the helper
the same signal twice, and [#28] found that a second one can break the restore.
Have the **root** window ready.

1. In the **watch** window, start the loop from step 8 again.

2. Open a **fourth** window, and run this there. Use a plain Terminal window,
   not tmux or anything else that keeps a session alive:

   ```sh
   ~/pam-duo-real-tests/bin/pam-duo-macos-updater rebuild --reinstall
   ```

3. **Approve** the first push.

4. Wait for `Approve this second push to prove the new module works:`. Don't
   answer that push. Note the time, and close the fourth window only. If
   Terminal asks, choose **Terminate Processes**.

5. Now **deny** the second push. Never approve it: if anything were still
   listening, that could keep the new module.

6. Watch for the old module to come back, for up to 4 minutes. Then stop the
   loop with Ctrl-C, and read the end of the build log:

   ```sh
   tail -n 2 ~/Library/Logs/pam-duo-macos-updater/build-*.log(om[1])
   ```

7. Do [the check after each install](#the-check-after-each-install). Whatever
   the table below says, it's a **fail** unless the checksum is the last one you
   noted before this step.

| What you see                                                           | What it means                                                                                                |
| :--------------------------------------------------------------------- | :----------------------------------------------------------------------------------------------------------- |
| Back within a few seconds, and the log says it restored the old module | **Pass:** closing the window made the helper restore it                                                      |
| Back about 3 minutes after the swap, with the same log line            | **Unclear:** it's safe, but the helper never noticed the window close. Record it                             |
| Not back, or the log says `RESTORE FAILED`                             | **Fail,** most likely [#28]. [Put the old module back](#put-the-old-module-back), and record it on [#28] too |

**Undo:** the restore is the undo, as in step 8.

### Step 10: restart the Mac during the proof

A restart ends the helper before it has an answer. This shows whether the tool
still knows, afterwards, that the install never finished.

- **Skip it unless step 8 showed the mark,** which needs [#24].
- **Skip it unless step 2's denied `sudo` ended at a `Password:` prompt.** An
  unproven module may be live after the restart, and your password is then the
  way back.
- **Save your work first.** The restart doesn't ask.

1. In the **watch** window, note the number of the module that works now:

   ```sh
   stat -f %i /usr/local/lib/pam/pam_duo.so
   ```

2. In the **main** window:

   ```sh
   ~/pam-duo-real-tests/bin/pam-duo-macos-updater rebuild --reinstall
   ```

3. **Approve** the first push, and **deny** the second, each time it's sent.

4. In the **watch** window, run the `stat` command again. The number must have
   changed. Note the new one.

5. Restart from the **root** window, within 2 minutes of approving the first
   push. The helper gives up 3 minutes after it swaps the module, so this
   restarts only while the mark is still there:

   ```sh
   if /bin/ls /usr/local/lib/pam/pam_duo.so.swapped; then /sbin/shutdown -r now; fi
   ```

   If it says `No such file or directory` and nothing restarts, the helper has
   already put the old module back, and nothing was tested. Start again from
   item 1.

6. Log in, open a **main** window, and look before you use `sudo`:

   ```sh
   /bin/ls -l /usr/local/lib/pam/pam_duo.so.swapped
   ```

   ```sh
   stat -f %i /usr/local/lib/pam/pam_duo.so
   ```

   ```sh
   ~/pam-duo-real-tests/bin/pam-duo-macos-updater status
   ```

   | The mark | The number     | What it means                                                                                                                     |
   | :------- | :------------- | :-------------------------------------------------------------------------------------------------------------------------------- |
   | There    | The one from 4 | **Pass so far:** the new module is live, and `status` must say `WARNING: an install didn't finish, so test sudo now`              |
   | Gone     | Neither        | **Pass so far:** the helper restored the old module as the Mac shut down, and `status` doesn't warn                               |
   | Gone     | The one from 4 | **Fail:** an unproven module is live with no warning. [Put the old module back](#put-the-old-module-back), and record it on [#24] |
   | There    | Anything else  | **Unclear:** the restore stopped partway. Record it and go on, as the next install should finish it                               |

7. [Get your ways back ready](#get-your-ways-back-ready) again, but skip its
   item 3, or you might replace the good copy with the unproven module. If no
   push arrives for the root window, use your password.

8. In the **main** window, install once more, and **approve** both pushes:

   ```sh
   ~/pam-duo-real-tests/bin/pam-duo-macos-updater rebuild --reinstall
   echo "exit $?"
   ```

9. Read what the helper did:

   ```sh
   grep -E '^(an earlier|restored|proven)' ~/Library/Logs/pam-duo-macos-updater/build-*.log(om[1])
   ```

10. Do [the check after each install](#the-check-after-each-install).

**Pass,** all of:

- One of the two passes in the table.
- `exit 0`, and a `proven after` line.
- If the mark was there, the lines
  `an earlier install didn't finish; restoring first` and
  `restored the previous module` come before it.

**Undo:** [Put the old module back](#put-the-old-module-back).

### The check after each install

Run this in the **main** window after steps 7 to 10.

1. Prove that `sudo` still works through Duo, with the password unable to stand
   in for it. **Approve** the push:

   ```sh
   sudo -k
   ```

   ```sh
   SUDO_ASKPASS=/usr/bin/false sudo -A /usr/bin/true
   echo "exit $?"
   ```

   It takes 1 push, and prints `exit 0`.

2. Look for anything left behind:

   ```sh
   /bin/ls -li /usr/local/lib/pam /var/run/ | grep -E 'pam[-_]duo'
   ```

   Names ending in `.la`, `.so`, `.previous`, `.before-tests` and `.lock` are
   fine. None should end in `.new`, `swapped` or `confirmed`.

3. Note the module's checksum. Its first 12 characters are enough:

   ```sh
   shasum -a 256 /usr/local/lib/pam/pam_duo.so
   ```

4. Forget the approval:

   ```sh
   sudo -k
   ```

## Part 3: the next day

### Step 11: let the daily job run on its own

1. Before you stop for the day, note the number of runs:

   ```sh
   launchctl print gui/$(id -u)/io.github.jjloneman.pam-duo-macos-updater-check | grep -E '^.(state|runs|last exit code) ='
   ```

2. Leave the Mac on and yourself logged in. After 10:00 the next day, run that
   again, then:

   ```sh
   tail -n 10 ~/Library/Logs/pam-duo-macos-updater/check.log
   ```

**Pass:** exactly one more run, `last exit code = 0`, and a `check starting`
line stamped 10:00 that day, followed by `check finished`.

**Undo:** the two commands in step 12 that remove the job.

### Step 12: clean up

1. [Record the results](#record-the-results).

2. Remove the daily job, which points at the test copy. Without the second
   command it would load again at your next login:

   ```sh
   launchctl bootout gui/$(id -u)/io.github.jjloneman.pam-duo-macos-updater-check
   ```

   ```sh
   rm ~/Library/LaunchAgents/io.github.jjloneman.pam-duo-macos-updater-check.plist
   ```

3. In the **root** window, once
   [the check after each install](#the-check-after-each-install) has passed one
   last time, remove the spare copy:

   ```sh
   rm /usr/local/lib/pam/pam_duo.so.before-tests
   ```

4. Close the **root** window.

5. Move `~/pam-duo-real-tests` to the Trash.

The helper and the topic file can stay, as switching over needs both.

## If something goes wrong

**First, wait 3 minutes.** The helper restores the old module by itself if no
approval arrives. Keep the **root** window open, and don't start another
install.

### Put the old module back

Use this if an install didn't restore it, if the log says `RESTORE FAILED`, or
to go back to the module from before the tests. All of it is for the **root**
window.

1. Copy it beside the live one, then rename it into place, so `sudo` never sees
   half a file:

   ```sh
   cp -p /usr/local/lib/pam/pam_duo.so.before-tests /usr/local/lib/pam/pam_duo.so.new
   ```

   ```sh
   mv -f /usr/local/lib/pam/pam_duo.so.new /usr/local/lib/pam/pam_duo.so
   ```

2. Clear the mark of an unfinished install. If it stays, the daily check keeps
   alerting, and the next install first "restores" the tool's own backup over
   what you just put back. With [#24], a restart doesn't clear it. This also
   clears the proof that an approval leaves when it comes too late, as
   [the script](#the-script-for-the-builds-and-installs) won't start over one:

   ```sh
   find /var/run/ /usr/local/lib/pam/ -maxdepth 1 \( -name 'pam*duo*swapped' -o -name 'pam*duo*confirmed' \) -print -delete
   ```

3. Do [the check after each install](#the-check-after-each-install).

### Turn Duo off

Use this if `sudo` still doesn't work. In the **root** window:

```sh
mv /etc/pam.d/sudo_local /etc/pam.d/sudo_local.off
```

`sudo` then asks for your password, as on a Mac that was never set up. Touch ID
for `sudo` goes off too. To turn both back on:

```sh
mv /etc/pam.d/sudo_local.off /etc/pam.d/sudo_local
```

### If the root window is gone

If `sudo` still takes your password, open a new root window. If it doesn't, this
asks for your password without using `sudo`, and turns Duo off:

```sh
osascript -e 'do shell script "/bin/mv /etc/pam.d/sudo_local /etc/pam.d/sudo_local.off" with administrator privileges'
```

If that fails too, start the Mac in Recovery and rename the same file from its
Terminal. There it's under `/Volumes`, in your data volume's
`private/etc/pam.d`. This last way wasn't tried.

## Record the results

Copy this, fill it in, and post it as a comment on [#7], or give it to an agent
to post. For a step [the script](#the-script-for-the-builds-and-installs) ran,
post its own file instead of filling in the row.

- **Leave out** keys, the API hostname, the ntfy topic, and any path with your
  user name in it. The first 12 characters of a checksum are enough.
- **Record a failure as it happened,** then the run that passed.

```markdown
- Date, commit:
- macOS, sudo, zsh:
- Duo settings (autopush, prompts):
- Versions installed (OpenSSL, duo_unix):

| Step                    | Result | Pushes | Notes                    |
| :---------------------- | :----- | -----: | :----------------------- |
| 2. Plain sudo, approved |        |        |                          |
| 2. Plain sudo, denied   |        |        |                          |
| 3. Touch ID stays out   |        |        |                          |
| 4. Build                |        |      0 |                          |
| 5. Daily job and alert  |        |      0 |                          |
| 6. Helper               |        |        |                          |
| 7. Approved install     |        |        | proven after:            |
| 7. Check that waited    |        |      0 | waiting at, finished at: |
| 8. Denied install       |        |        | swapped at, restored at: |
| 9. Closed terminal      |        |        | closed at, restored at:  |
| 10. Restart             |        |        | mark there, file number: |
| 11. Daily job at 10:00  |        |      0 | runs before, runs after: |
```

A follow-up pull request then updates the README's "What has been tested" and
the "Not verified" part of each record a result settles.

## When to run them again

| What changed                                        | Steps to repeat |
| :-------------------------------------------------- | :-------------- |
| `libexec/pam-duo-macos-updater-root`                | 6 to 10         |
| `lib/install.zsh`                                   | 7 to 10         |
| How the daily job is loaded, or the lock            | 5, 7 and 11     |
| How the module is built or verified                 | 4 and 7         |
| `lib/touch_id.zsh`, or a new major version of macOS | 3, then 7       |

Step 12 removed the test copy and the daily job, so put back what you need
first:

1. Get a new copy, as in [step 1](#step-1-get-a-copy-nothing-else-will-change).
2. For steps 7 and 11, load the job, as in item 3 of
   [step 5](#step-5-run-the-daily-job-and-get-a-real-alert).
3. For steps 6 to 10, start from
   [Get your ways back ready](#get-your-ways-back-ready).

[The script](#the-script-for-the-builds-and-installs) can repeat step 4 and
steps 7 to 10. Repeat its four extra cases whenever you repeat those.

## What this doesn't test

- **A power cut during the proof.** [#24] covers it, and step 10 tries the
  nearest safe thing, a restart. One good power cut wouldn't prove the next.
- **A real release going through the 7-day wait.** Only time can show that.
- **An install with `autopush` off.** What would happen is read from Duo's
  source, not run.
- **Whether a job with no terminal can send a push.**

## What was checked

- **Tested 2027-01-02, without root:** step 4's output, from a real build with a
  throwaway home folder. A daily check started during that build logged the
  `waiting` line, and went on once the build ended, but launchd didn't start it.
  Step 8's loop and the search for the unfinished install's mark ran on scratch
  files.
- **Tested 2027-01-02, from a log:** another job on this Mac, whose schedule
  also gives an hour and no minute, started once a day at that hour. launchd's
  manual calls a missing minute a wildcard, which reads as if it would start
  every minute.
- **Inferred 2027-01-02, from the code:** every other message, and how many
  pushes each step takes [^daily-check] [^helper] [^helper-install] [^install]
  [^launchd]. Duo's `prompts` default is from
  [Why the proof needs autopush](../decisions/autopush.md).
- **Tested 2026-11-06, with the earlier script:** that `sudo` says a password is
  required after a denied push
  ([two approvals](../decisions/two-approvals.md#why)).
- **Inferred 2027-01-02, from [#24]'s change before it merged:** where the mark
  of an unfinished install is, and all of step 10.
- **Tested 2027-01-02, with a stand-in `sudo` and build:** the script's cases,
  from a copy of the repo in a scratch folder, with the real install code and a
  copy of the helper. The test made the terminal that Ctrl-C was typed at, and
  only played the restart.
- **Inferred 2027-01-02, from the code:** what the script expects of each
  case.[^expectations]
- **Sourced 2027-01-02, from macOS's `sudoers` manual:** with
  `timestamp_timeout` set to 0, `sudo` asks every time.
- **Not checked:** which of step 10's outcomes macOS gives, how long a push
  lasts before it expires, whether closing a window or Ctrl-C reaches the helper
  through the real `sudo`, and the commands that need root or your password.

The messages are from the code as of 2027-01-02. [#29] and [#30] will change
some of them.

[^daily-check]: The daily check and its alerts.

[^expectations]: What the script expects of each case.

[^helper]: The root-owned helper.

[^helper-install]: The helper's install and its checks.

[^install]: The install and its two approvals.

[^launchd]: The daily job.

[^script]: The script for the builds and installs.

[#7]: https://github.com/jjloneman/pam-duo-macos-updater/issues/7
[#24]: https://github.com/jjloneman/pam-duo-macos-updater/issues/24
[#28]: https://github.com/jjloneman/pam-duo-macos-updater/issues/28
[#29]: https://github.com/jjloneman/pam-duo-macos-updater/issues/29
[#30]: https://github.com/jjloneman/pam-duo-macos-updater/issues/30
[#36]: https://github.com/jjloneman/pam-duo-macos-updater/issues/36
[#66]: https://github.com/jjloneman/pam-duo-macos-updater/issues/66
