# flatpak — MyWhoosh as a Flatpak

Two Flatpaks that run MyWhoosh under a self-built Wine Staging, with Bluetooth
from BlueZ, exactly as the container and Lutris installs do.

| File | What it is |
|---|---|
| `de.kastenklicker.MyWhoosh.BaseApp.yml` | The base app: wine-staging 11.20, wine-mono and DXVK — built once, shared by both editions |
| `de.kastenklicker.MyWhoosh.BaseApp.arm.yml` | Experimental ARM64 base app (`arm` branch): Wine 12.0-rc2 ARM64EC + FEX + DXVK ARM64X — see the ARM64 status section |
| `dxvk-armv8-a.patch` | Patches DXVK's ARM64X cross file to `-march=armv8-a -moutline-atomics` (see the ARM64 status section) |
| `de.kastenklicker.MyWhoosh.yml` | The standard edition (builds on the base app): the Bluetooth stack and `run.sh` |
| `de.kastenklicker.MyWhoosh.HD.yml` | MyWhoosh HD (builds on the base app): a different store id, plus vkd3d-proton for its Direct3D 12 rendering |
| `run.sh` | The entry point (adaptation of `container/entrypoint.sh`): creates the prefix, installs the game from the Microsoft Store on first launch, runs `mywhoosh-ble.sh start`, the game, `stop` |
| `*.desktop`, `*.metainfo.xml`, `*.svg` | Desktop integration (two entries: MyWhoosh and MyWhoosh HD) and the app icon |
| `inhibit.py` | Inhibits screen lock and suspend through the XDG portal while the game runs |
| `build.sh` | `flatpak-builder` wrapper: `./build.sh [standard\|hd] [--bundle]` |

## Build and run

```sh
cd flatpak
./build.sh            # build and install both editions (--user)
flatpak run de.kastenklicker.MyWhoosh      # MyWhoosh
flatpak run de.kastenklicker.MyWhoosh.HD   # MyWhoosh HD
```

The first launch downloads the game (about 2 GB, 4.5 GB for HD) into the app's
own data directory and keeps it up to date at each launch, as the container
does.

## Why Wine is built from source

The game's launcher runs the bundled VC++ redistributable on first launch. The
Flathub Wine (`org.winehq.Wine`) is stable **11.0**, whose WiX bootstrapper
fails under Wine with "Invalid handle" — a pop-up that stops the game. The
container and Lutris installs run **wine-staging 11.20**, which does not. So the
base app builds wine-staging 11.20 from source (wine 11.20 + the staging
patchset, multiarch WOW64 via the `mingw-w64` SDK extension) and pins wine-mono
11.3.0, matching `container/Dockerfile` exactly. Samba, krb5, ODBC and OpenCL are
omitted — the game needs none of them.

## Sandbox

The finish-args are the minimum the game needs:

- `--socket=wayland`, `--socket=fallback-x11` — display (Wine's Wayland driver
  on Wayland sessions, X11/XWayland otherwise)
- `--socket=pulseaudio`, `--device=dri` — sound and the GPU (DXVK needs Vulkan,
  which the GL driver extension supplies)
- `--share=network`, `--share=ipc` — the Store download and X11 shared memory
- `--system-talk-name=org.bluez` and `--system-talk-name=org.freedesktop.Avahi`
  — the helper talks to BlueZ (Bluetooth sensors) and Avahi (BikeControl, Wahoo
  Direct Connect) on the system bus **in-sandbox**; no `flatpak-spawn --host`
- `--talk-name=org.freedesktop.Notifications` — the updater's progress messages

Everything else — the prefix, the game, the logs — lives under the app's own
data directory, never on the host filesystem.

**Known limitation:** ANT+ USB sticks do not work in the Flatpak. The bridge
opens `/dev/serial/by-id/…`, and Flatpak has no fine-grained device-node grant;
Bluetooth and network devices are unaffected.

## ARM64 status (`arm` branch)

There is an experimental ARM64 base app
(`de.kastenklicker.MyWhoosh.BaseApp.arm.yml`) that runs MyWhoosh's x86-64 build
on aarch64 through Wine's ARM64EC support: FEX is the emulator, DXVK is built as
ARM64X, and the Bluetooth/WinRT shims run unchanged. The emulation pipeline
works end to end — the game's x86-64 code actually executes — but it stops at
the GPU.

**Works:** Wine 12.0-rc2 (`arm64ec,aarch64`) + FEX (`libarm64ecfex.dll` and
`libarm64ecfex.so`) + DXVK (ARM64X). The game binary starts, and DXVK brings up
its Vulkan instance and enumerates adapters.

**Three fixes this branch needed** to get the emulator really executing:

- the native FEX unixlib (`libarm64ecfex.so`) — Wine 12 loads the emulator as
  PE **and** unix `.so`, but the build only shipped the `.dll`;
- portable FEX flags (`-DTUNE_ARCH=generic -DTUNE_CPU=none
  -DRANGES_NATIVE=OFF`) — the default `TUNE_CPU=native` emitted **SVE**
  instructions, illegal on the Cortex-A72;
- DXVK `-march=armv8-a -moutline-atomics` (via `dxvk-armv8-a.patch`) — the
  default `-march=armv8.2-a` emitted **LSE** atomics, also illegal there.

**Hard blocker:** DXVK needs the Vulkan **`depthClamp`** feature for D3D11 (UE5
needs feature level 11.0). `depthClamp` is an optional `VkPhysicalDeviceFeatures`
flag — *not* part of Vulkan 1.3, so a 1.3-conformant GPU can still lack it. The
VideoCore VI (V3D 4.2, Pi 4/CM4) does not expose it, so DXVK reports "No
adapters found" and the game cannot render. llvmpipe (software) is skipped by
DXVK and would be unusable anyway. VideoCore VII (V3D 7.x, Pi 5) *does* have
hardware `depthClamp` and passes this check — but DXVK 3.x may then want other
features VideoCore VII also lacks (reportedly `multiDrawIndirect`), so a Pi 5 is
promising but unverified. In short the stack needs a GPU with Vulkan 1.3 +
`depthClamp` (plus whatever else DXVK 3.x requires) — e.g. a Pi 5, a CM4/CM5
with a PCIe GPU, or Apple Silicon.

## Notes for maintainers

- The app icon (`de.kastenklicker.MyWhoosh.svg`) is **original artwork** — not
  MyWhoosh's logo — deliberately, to avoid shipping their trademark. Keep it
  that way.
- The versions pinned in the base-app manifest: wine-staging 11.20, wine-mono
  11.3.0, DXVK 2.6.2, and (in the HD manifest) vkd3d-proton 3.0.1, plus the
  `mywhoosh-bleshim` release archive (v0.3.1). Bump them together, in step with
  a `../dist.sh` release.
- `run.sh` sets `MYWHOOSH_NO_FLATPAK_SPAWN=1` and `MYWHOOSH_PYTHONPATH` so
  `mywhoosh-ble.sh` and the helper run in-sandbox against BlueZ instead of
  escaping to the host (see `../lutris/mywhoosh-ble.sh`).
- The two manifests overlay `../lutris/mywhoosh-ble.sh` and
  `../lutris/mywhoosh-update.py` from the checkout onto the pinned release
  archive, so the Flatpak-aware changes are included without a release.
- `MYWHOOSH_SELF_UPDATE=0`: the Flatpak's own update replaces the Bluetooth
  stack, so `mywhoosh-ble.sh` must not.
- Wine lives in the base app, so it is compiled once; the editions only rebuild
  the Bluetooth stack, the helper's Python and the launcher, which is fast.
