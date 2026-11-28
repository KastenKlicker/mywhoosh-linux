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

## Flathub Bluetooth permission

The helper needs host `python3`, `dbus-python` and PyGObject. Flathub Bottles
cannot access BlueZ directly; it must be allowed to start the helper on the
host. **We recommend granting this with Flatseal**:

1. Install and open [Flatseal](https://flathub.org/apps/com.github.tchx84.Flatseal).
2. Select **Bottles** in the application list.
3. Find **Session Bus → Talk** and add/enable `org.freedesktop.Flatpak`.
4. Fully quit and restart Bottles.

This grants Bottles only the host-command interface it needs. If you prefer the
terminal, the equivalent command is:

```sh
flatpak override --user --talk-name=org.freedesktop.Flatpak com.usebottles.bottles
```

It is normal for this command to print nothing. You can verify it with:

```sh
flatpak override --user --show com.usebottles.bottles
```

The Flathub app already shares the network namespace. If the permission is
missing, the game still launches, but Bluetooth sensors will not be found.
Install the host Python packages if the launch log reports they are missing:
`python3-dbus` and `python3-gi` on Debian/Ubuntu, `python3-dbus` and
`python3-gobject` on Fedora, or `python-dbus` and `python-gobject` on Arch.

## Updating an existing installation

Installations made with the original `v0.2.0` helper may show an obsolete
`MONO_PATH` warning that mentions Lutris. Bluetooth can still work; the warning
comes from the old helper script in the bottle. After downloading the new
`mywhoosh-bleshim-v0.3.0.tar.gz` release archive, close the game and Bottles,
then extract the archive contents over the bottle's
`drive_c/MyWhooshSupport` directory, allowing the existing helper files to be
replaced. This updates the helper without reinstalling the game.

To select a specific adapter when more than one is powered, add
`MYWHOOSH_BLE_ADAPTER=hciN` to the program's environment variables in Bottles.
The default automatically selects the only powered adapter, or `hci0` when
there are several.

## Installer repository layout

`index.yml` is the catalog Bottles reads; `Games/` contains the installer
manifests. The Bottles release archives contain the helper and updater used by
these manifests. Update the `shim_release` assignment in both manifests when
publishing a new shim release.
