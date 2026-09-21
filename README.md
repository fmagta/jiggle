# jiggle

A small command-line tool that keeps a Mac awake. It holds a display-sleep power
assertion and, optionally, nudges the mouse pointer a pixel back and forth on a
timer.

## Why both

The two halves solve different problems, and either one works on its own.

The power assertion is the same IOKit mechanism `caffeinate -d` uses. It tells
macOS not to sleep the display, and it needs no special permissions. This is the
correct fix for an actual sleeping machine.

The mouse nudge exists for software that ignores power assertions and watches HID
input directly to decide whether you are at your desk — presence indicators and
some idle timers work this way. A held assertion is invisible to them; a moved
cursor is not. The screen saver is in this group too: it runs off the HID idle
timer, so no power assertion stops it.

Each nudge picks a random offset, up to `--pixels` in each axis, and leaves the
cursor at the new point rather than stepping back. A step out and straight back
is a net-zero pair of moves, and those can coalesce before IOHIDSystem sees
them, which leaves the idle timer running.

Use `--no-move` or `--no-assert` to run just one half.

## Install

Requires the Swift compiler, which ships with the Xcode Command Line Tools
(`xcode-select --install`).

```sh
make install          # builds, then copies to ~/.local/bin/jiggle
```

Set `PREFIX` to install somewhere else:

```sh
make install PREFIX=/usr/local
```

Make sure the install directory is on your `PATH`.

## Usage

```sh
jiggle                # random nudge up to 10pt every 10s, hold the assertion, until Ctrl-C
jiggle -i 60 -p 2     # every 60 seconds, up to 2 points
jiggle -t 180         # stop automatically after 180 minutes
jiggle --no-move      # hold the assertion only, never touch the mouse
jiggle --no-assert    # move the mouse only, hold no assertion
```

| Flag | Meaning | Default |
| --- | --- | --- |
| `-i`, `--interval N` | Seconds between nudges | 10 |
| `-p`, `--pixels N` | Largest random nudge distance in points, minimum 1 | 10 |
| `-t`, `--duration M` | Stop after M minutes, 0 for no limit | 0 |
| `--no-move` | Hold the assertion, skip the mouse | off |
| `--no-assert` | Move the mouse, skip the assertion | off |
| `-h`, `--help` | Show help | |

Run it in the background and stop it later:

```sh
nohup jiggle >/dev/null 2>&1 &
pkill jiggle
```

## Checking that it works

```sh
pmset -g assertions | grep jiggle
```

You should see a `NoDisplaySleepAssertion` owned by the `jiggle` process. When
the process exits the assertion disappears, including after a hard kill, because
the kernel drops assertions when their owning process dies.

`pmset -g assertions` is also how to diagnose the opposite problem. A tool that
sets `PreventUserIdleSystemSleep` but leaves `PreventUserIdleDisplaySleep` at 0
keeps the machine running while the screen still sleeps and locks, which usually
reads as "it didn't work".

## Accessibility permission

Synthetic mouse events require Accessibility permission for whichever app runs
`jiggle` — Terminal, iTerm, your editor. Grant it under System Settings →
Privacy & Security → Accessibility. Without it, the nudges are silently
discarded and `jiggle` prints a warning at startup. The power assertion is
unaffected.

## Run it as a LaunchAgent

`make install-agent` installs a per-user LaunchAgent that starts `jiggle` at
login and restarts it if it dies:

```sh
make install-agent      # install, load, and start it now
make uninstall-agent    # stop, unload, and remove it
```

The agent logs to `~/Library/Logs/jiggle.log`. Check on it with:

```sh
launchctl print gui/$(id -u)/com.fmagta.jiggle | head
```

`KeepAlive` is on, so `pkill jiggle` is not how you stop it — launchd starts a
new one within seconds. Stop it with `make uninstall-agent`, or for one boot:

```sh
launchctl bootout gui/$(id -u)/com.fmagta.jiggle
```

Pass different flags by editing `ProgramArguments` in
`~/Library/LaunchAgents/com.fmagta.jiggle.plist`, then re-running
`make install-agent`.

### Accessibility under launchd

This is the catch. Accessibility permission is granted to a *binary*, not
inherited from a parent, so the grant your terminal holds does nothing for a
jiggle that launchd started — it is not a child of the terminal. The agent needs
its own entry for `~/.local/bin/jiggle` under System Settings → Privacy &
Security → Accessibility, added with the `+` button (press ⌘⇧G in the file
picker to type a path, since `~/.local` is hidden).

The binary is unsigned, so macOS identifies it by path and content hash, and
`make install` replaces it with a new hash. Expect to re-approve the entry after
a rebuild. Until you do, the agent still holds the power assertion — only the
nudges are discarded, and `~/Library/Logs/jiggle.log` says so.

## Notes

`SIGINT` and `SIGTERM` release the assertion and exit cleanly. `SIGHUP` is
ignored, so closing the terminal that started `jiggle` leaves it running.
