# MyWhoosh on Linux

[MyWhoosh](https://www.mywhoosh.com/) is a free indoor cycling and running app:
you ride a smart trainer at home and it puts you in a virtual world, alone or in
a race with other people.

It ships for Windows, macOS, iOS and Android — but not Linux. This repository
installs it on Linux with [Bottles](https://usebottles.com/) and
[Wine](https://www.winehq.org/), **and connects your Bluetooth sensors to it**
through your computer's own Bluetooth adapter or through the **MyWhoosh Link**
companion app.

---

## Before you start

- A 64-bit Linux system with [Bottles](https://usebottles.com/) installed
- `python3`
- Working Bluetooth: if `bluetoothctl scan on` shows your trainer when you
  pedal, you are ready

The install checks all of this at the end and tells you exactly what is missing,
so you do not have to get it right in advance.

> **Flathub Bottles users — Bluetooth permission required:** the Flatpak
> sandbox cannot reach Bluetooth directly. The easiest way to grant the
> required host permission is **[Flatseal](https://flathub.org/apps/com.github.tchx84.Flatseal)**
> (select Bottles, then allow `org.freedesktop.Flatpak` under **Session Bus →
> Talk**). Restart Bottles completely after changing it. The host also needs
> `python3-dbus` and `python3-gi` on Debian/Ubuntu, `python3-dbus` and
> `python3-gobject` on Fedora, or `python-dbus` and `python-gobject` on Arch.
> The equivalent terminal command and full steps are in
> [`bottles/README.md`](bottles/README.md).

---

## Install

Add this project's Bottles installer feed once, then choose your edition:

1. In Bottles, open **Preferences → Personal Installers** and set the URL to
   `https://raw.githubusercontent.com/KastenKlicker/mywhoosh-linux/main/bottles`.
2. Create a 64-bit Gaming bottle, open **Install Programs**, and select the
   edition you want.

Choose **MyWhoosh** or **MyWhoosh HD** — the same game with higher-resolution
assets and a separate install. Use a separate bottle for each edition.

Bottles then does everything itself:

1. installs into the selected 64-bit Wine prefix,
2. adds the Bluetooth support to the prefix and puts the Linux-side helper and
   the game updater beside the prefix's game directory,
3. downloads the MyWhoosh package straight from the Microsoft Store and
   installs it into the prefix, in the same progress window as later updates,
4. wires the helper to start and stop with the game, and checks your setup.

The custom installers live in [`bottles/`](bottles/README.md); see that guide
for troubleshooting and development.

## Play

Launch it from Bottles like any other game. The Bluetooth helper starts with it
and stops when you quit; there is nothing to run by hand.

MyWhoosh refuses to start once a newer version is out, so each launch first asks
the Microsoft Store, which takes a fraction of a second. When there is an
update, a progress window appears and the new version is downloaded and
installed before the game starts — a few minutes, during which the updater
shows its own progress window. If the check or the download fails, or you
cancel it, the installed version starts as it is, and an interrupted download
picks up where it stopped at the next launch. To turn this off, set
`MYWHOOSH_AUTO_UPDATE=0` in the program's environment variables in Bottles.

## Connect your trainer and sensors

Pair them from MyWhoosh's own device screen, exactly as you would on Windows.

**Wake the sensor first** — pedal a turn, or touch the strap. A trainer that is
asleep does not advertise itself, so nothing can find it: this is the single
most common reason a device does not show up.

Several sensors at once are fine (a trainer and a heart-rate strap, say); each
gets its own connection.

Connecting can take up to a minute, longer if the sensor was asleep. The game
stays usable while it waits.

Still nothing? [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) goes through it step
by step.

## Using a phone instead

If you would rather bridge your sensors from a phone, the **MyWhoosh Link**
companion app still works and needs nothing from this repository:

- **Android:** [MyWhoosh Link on Google Play](https://play.google.com/store/apps/details?id=com.whoosh.companion)
- **iOS:** [MyWhoosh Link on the App Store](https://apps.apple.com/be/app/mywhoosh-link/id1561724525)

## How it works, briefly

MyWhoosh talks to sensors through a Windows API (WinRT) that Wine does not
implement. The game's own Bluetooth code is therefore fine — it is simply
calling something that is not there.

So rather than change the game, this repository supplies the missing piece. The
game asks for a library called `Windows`; it gets one, written here, whose
answers come from BlueZ, the Linux Bluetooth stack. The game cannot tell the
difference, and **no file in the game's directory is ever touched** — which
matters, because MyWhoosh checks its own files and quietly stops using them if
they change.

| Directory | What it is |
|---|---|
| [`bottles/`](bottles/README.md) | Bottles installer feed, the script that runs the helper beside the game, and the game updater |
| [`bleshim/`](bleshim/README.md) | The Bluetooth support: the library the game loads, plus the Linux helper that speaks to BlueZ |
| [`exportshim/`](exportshim/README.md) | Four game entry points Wine's .NET runtime cannot handle, replaced in memory |
| [`winmd/`](winmd/README.md) | The same library with Bluetooth switched off — what the game needs just to start |
| [`tools/`](tools/README.md) | Small programs that read the game's own code, so decisions here are based on it |
| [`patch/`](patch/README.md) | An older, launch-only approach, kept for reference |
| `dist.sh` | Builds and publishes the release the installers download |

Contributions are welcome. [`CONTRIBUTING.md`](CONTRIBUTING.md) is the map for anyone
working on the code.
