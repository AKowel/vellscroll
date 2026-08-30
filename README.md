# Vellscroll

Invert scroll direction per device on macOS. Free, no account, no telemetry.

macOS has exactly one "Natural scrolling" checkbox, and it applies to every
pointing device at once. If you want natural scrolling on a trackpad and
traditional scrolling on an external mouse — which is what most people who use
both actually want — System Settings cannot express it. Vellscroll can.

Part of [Vellund](https://vellund.com).

## What it does

A menu bar app with four switches: invert the mouse wheel, invert the trackpad,
optionally invert horizontal scrolling too, and launch at login. That's all.

By default it inverts the mouse and leaves the trackpad alone, which is the
reason most people install something like this.

## How it tells a mouse from a trackpad

macOS does not label scroll events by device. What it exposes is whether a
scroll is **continuous** — a smooth stream of small deltas from a gesture
surface — or **discrete**, the notched clicks of a traditional wheel. Vellscroll
treats continuous as trackpad and discrete as mouse.

One consequence worth knowing: a **Magic Mouse scrolls by gesture**, so it
reports continuous and is treated as a trackpad. That is usually what you want,
since it behaves like one, but it does mean the "Mouse wheel" switch will not
affect it.

## Requirements

macOS 14 or later, and Accessibility permission. Changing scroll events — as
opposed to merely watching them — requires it. Vellscroll reads no keystrokes
and sends nothing anywhere.

## Building

```
swift build
swift test
./Scripts/bundle.sh            # assembles build/Vellscroll.app
swift Scripts/make-icon.swift  # regenerates the icon
```

The bundle script auto-selects a signing identity from your keychain, which
makes the Accessibility grant survive rebuilds. Ad-hoc signing silently loses it
every build, and the only symptom is scrolling quietly going back to normal.

## How it's put together

`VellscrollCore` holds the decision logic — which device gets inverted, on which
axis — with no AppKit and no event taps, so the rules are testable without a
mouse. Everything that touches the system is in `Vellscroll`.

Two things worth knowing if you read the code:

- **The tap callback never hops to the main actor.** Scroll events arrive in a
  dense stream; queueing each one behind the UI would add latency to every
  scroll and risk the system disabling the tap for being slow. Settings are
  published into a lock the callback reads directly.
- **A disabled tap must be re-enabled.** macOS switches off a tap that takes too
  long or on certain user input. Handling `tapDisabledByTimeout` is not
  optional — without it the app silently stops working and nothing says so.

## Prior art

[Scroll Reverser](https://pilotmoon.com/scrollreverser/), [Mos](https://mos.caldis.me/),
[LinearMouse](https://linearmouse.app/) and UnnaturalScrollWheels all solve this
and are all free. Vellscroll exists to be small, to explain itself, and to sit
alongside [Vellsnap](https://github.com/AKowel/vellsnap) as part of one suite.

## Licence

MIT. See [LICENSE](LICENSE).
