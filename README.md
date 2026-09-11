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
cursor is not.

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
jiggle                # nudge 1pt every 30s, hold the assertion, until Ctrl-C
jiggle -i 60 -p 2     # every 60 seconds, 2 points
jiggle -t 180         # stop automatically after 180 minutes
jiggle --no-move      # hold the assertion only, never touch the mouse
jiggle --no-assert    # move the mouse only, hold no assertion
```

| Flag | Meaning | Default |
| --- | --- | --- |
| `-i`, `--interval N` | Seconds between nudges | 30 |
| `-p`, `--pixels N` | Nudge distance in points | 1 |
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

## Notes

The cursor bounces left instead of right when it is within a pixel of the right
screen edge, so it never pins itself into a corner. `SIGINT` and `SIGTERM`
release the assertion and exit cleanly.
