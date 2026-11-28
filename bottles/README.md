# Bottles installers

This directory is a personal installer repository for Bottles. It provides
MyWhoosh and MyWhoosh HD as separate programs, each for a 64-bit Gaming bottle.

## Install

1. In Bottles, open **Preferences → Personal Installers** and set the
   repository URL to:

   ```text
   https://raw.githubusercontent.com/KastenKlicker/mywhoosh-linux/main/bottles
   ```

2. Restart Bottles or refresh the installer list.
3. Create a 64-bit Gaming bottle, open its **Install Programs** page and choose
   **MyWhoosh** or **MyWhoosh HD**.

The installer downloads the game from the Microsoft Store, installs the
Microsoft Visual C++ 2015–2022 x64 runtime, and adds the Bluetooth shim
assemblies beside the game's binaries without changing any existing game files.
Bottles' pre- and post-launch scripts start and stop the BlueZ helper. Install
each edition in its own bottle. The updater runs automatically before each
launch and restores the shim files after an update; set
`MYWHOOSH_AUTO_UPDATE=0` in that program's environment to disable it.

The helper needs host `python3`, `dbus-python` and PyGObject. For Flathub Bottles,
the sandbox cannot access BlueZ directly. To let the launch script start the
helper on the host, allow the Flatpak host-command interface and shared network:

```sh
flatpak override --user --talk-name=org.freedesktop.Flatpak com.usebottles.bottles
```

Restart Bottles after changing the permission. The Flathub app already shares
the network namespace. If host spawning is not available, the game still
launches, but Bluetooth sensors will not be found.

To select a specific adapter when more than one is powered, add
`MYWHOOSH_BLE_ADAPTER=hciN` to the program's environment variables in Bottles.
The default automatically selects the only powered adapter, or `hci0` when
there are several.

## Installer repository layout

`index.yml` is the catalog Bottles reads; `Games/` contains the installer
manifests. The Bottles release archives contain the helper and updater used by
these manifests. Update the `shim_release` assignment in both manifests when
publishing a new shim release.
