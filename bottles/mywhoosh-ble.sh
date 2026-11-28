#!/usr/bin/env bash
# The Linux half of the Bluetooth stack, as Bottles drives it.
#
#   mywhoosh-ble.sh check     once, at the end of the install
#   mywhoosh-ble.sh start     Bottles' pre-launch script: updates the game,
#                             then starts the helper
#   mywhoosh-ble.sh stop      Bottles' after-exit script
#
# The installer copies this with blehelper.py into the prefix and registers it
# as the program's pre-launch and after-exit scripts, so the helper comes and
# goes with the game. Without the helper, the game's Bluetooth simply reads as
# off -- there is no error
# on screen -- which is why `start` says so out loud instead of failing quietly.
#
# Nothing here ever exits non-zero: a problem with Bluetooth must not stop the
# game from launching, and a problem at install time must not throw away a
# finished download.  Say what is wrong, then get out of the way.
set -u

DIR="$(cd "$(dirname "$0")" && pwd)"
HELPER="$DIR/blehelper.py"
UPDATER="$DIR/mywhoosh-update.py"
PIDFILE="$DIR/blehelper.pid"
LOG="${MYWHOOSH_SHIM_LOG:-$DIR/session.log}"
PORT="${MYWHOOSH_BLE_PORT:-27019}"
ADAPTER="${MYWHOOSH_BLE_ADAPTER:-auto}"
# The assemblies the game loads instead of WinRT are copied beside the game's
# binary directory; the script and helper stay outside the replaceable game tree.
SHIM_DLLS="Windows.dll System.Runtime.WindowsRuntime.dll MyWhooshShim.dll"
# Where older installs copied them instead. Only a prefix with wine-mono
# installed in it ever probed that directory.
case "$DIR" in
    */drive_c/MyWhooshSupport) PREFIX="${DIR%/drive_c/MyWhooshSupport}" ;;
    *) PREFIX="$(dirname "$DIR")" ;;
esac
MONO_TREE="$PREFIX/drive_c/windows/mono/mono-2.0/lib"

# The pre-launch script may inherit the game's runtime environment. The helper
# runs inside Bottles and talks to BlueZ through the explicitly permitted system
# bus names; it must not escape the sandbox via flatpak-spawn.
clean_env() {
    unset LD_PRELOAD LD_LIBRARY_PATH PYTHONPATH PYTHONHOME
}

# Is something already serving the port?  Asked of /proc rather than by
# connecting to it: the helper serves one client at a time and a new connection
# drops the old one, so a probe would unsubscribe the sensors of a game that is
# already riding.  /proc/net/tcp lists the listening socket as 0100007F:<port>
# in state 0A, and needs no tool the distribution might not have.  A Flatpak
# shares the host's network namespace, so this is the same table there.
port_open() {
    local hex
    hex=$(printf '0100007F:%04X' "$PORT")
    grep -qi " $hex .* 0A " /proc/net/tcp 2>/dev/null
}

say() { echo "[mywhoosh-ble] $*"; }

# Both at install time and at launch: the same questions, asked of the machine
# rather than of the user.
deps_report() {
    local ok=0 ver selected err

    if ver=$(python3 -V 2>&1); then
        say "ok    python3 ($ver)"
    else
        say "MISSING python3 -- the helper cannot run at all"
        ok=1
    fi

    if python3 -c "import gi; gi.require_version('Gio','2.0'); from gi.repository import Gio, GLib" 2>/dev/null; then
        say "ok    PyGObject GIO D-Bus client"
    else
        say "MISSING PyGObject with GIO support"
        say "      Debian/Ubuntu:  sudo apt install python3-gi"
        say "      Fedora:         sudo dnf install python3-gobject"
        say "      Arch:           sudo pacman -S python-gobject"
        ok=1
    fi

    # Use the helper's adapter selection logic inside Bottles.
    # Preserve explicit overrides; auto selects again at every game launch.
    # Only stdout is the answer; diagnostics must not end up in --adapter.
    err=$(mktemp)
    if selected=$(python3 "$HELPER" --check-adapter --adapter "$ADAPTER" 2>"$err") \
       && [ -n "$selected" ]; then
        ADAPTER="$selected"
        say "ok    BlueZ adapter $ADAPTER"
    else
        say "WARN  $(tail -n 1 "$err")"
        say "      check with:  bluetoothctl list  /  bluetoothctl power on"
        say "      another adapter: set MYWHOOSH_BLE_ADAPTER in the Bottles program environment"
        ok=1
    fi
    rm -f "$err"

    # Network controllers (BikeControl and other OpenBikeControl devices) are
    # found over mDNS by avahi-daemon.  Optional: Bluetooth needs none of it,
    # so this never fails the check, it only says what will not be found.
    if python3 "$HELPER" --check-obc 2>/dev/null; then
        say "ok    Avahi mDNS browser available (OpenBikeControl)"
    else
        say "note  Avahi is unavailable -- Bluetooth still works, but OpenBikeControl"
        say "      discovery needs avahi-daemon and the org.freedesktop.Avahi permission"
    fi

    return $ok
}

# Confirm the shim was copied to the directory MONO_PATH resolves to for the
# game's Win64 executable, or that an older prefix has it in wine-mono's tree.
shim_reachable() {
    local game_dir
    for game_dir in "$PREFIX/drive_c/MyWhoosh" "$PREFIX/drive_c/MyWhooshHD"; do
        [ -f "$game_dir/MyWhoosh/Binaries/MyWhooshSupport/Windows.dll" ] && return 0
    done
    [ -f "$MONO_TREE/mono/4.5/mscorlib.dll" ] && [ -f "$MONO_TREE/Windows.dll" ]
}

# The game refuses to start once the Store has a newer build, and nothing else
# in a Bottles install can update it. The updater checks in a fraction of a
# second, shows its own progress when there is something to download, and
# leaves the installed game whole whatever happens -- so whatever it returns,
# the launch goes on.  It finds the game (MyWhoosh or MyWhooshHD) itself.
update_game() {
    case "${MYWHOOSH_AUTO_UPDATE:-1}" in
    0|no|false|off)
        say "game updates are off (MYWHOOSH_AUTO_UPDATE=$MYWHOOSH_AUTO_UPDATE)" | tee -a "$LOG"
        return ;;
    esac
    if [ ! -f "$UPDATER" ]; then
        say "no game updater in $DIR -- reinstall to get one" | tee -a "$LOG"
        return
    fi
    python3 -I "$UPDATER" "$(dirname "$DIR")" ||
        say "starting the installed game as it is" | tee -a "$LOG"
}

install_game_shim() {
    local game_dir binary_dir target dll
    for game_dir in "$PREFIX/drive_c/MyWhoosh" "$PREFIX/drive_c/MyWhooshHD"; do
        binary_dir="$game_dir/MyWhoosh/Binaries"
        if [ -f "$binary_dir/Win64/MyWhoosh-Win64-Shipping.exe" ]; then
            target="$binary_dir/MyWhooshSupport"
            mkdir -p "$target" || {
                say "could not create managed shim directory: $target" | tee -a "$LOG"
                return 1
            }
            for dll in $SHIM_DLLS; do
                if [ ! -f "$DIR/$dll" ]; then
                    say "missing managed shim assembly: $DIR/$dll" | tee -a "$LOG"
                    return 1
                fi
                cp -f "$DIR/$dll" "$target/$dll" || {
                    say "could not install managed shim assembly: $target/$dll" | tee -a "$LOG"
                    return 1
                }
            done
            say "installed managed shim assemblies in $target" | tee -a "$LOG"
            return 0
        fi
    done
    say "MyWhoosh-Win64-Shipping.exe was not found; cannot install the managed shim" | tee -a "$LOG"
    return 1
}

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a MyWhoosh -u critical "MyWhoosh: no Bluetooth" "$1" 2>/dev/null || true
    fi
    say "$1"
}

case "${1:-}" in
check)
    clean_env
    # Into the log as well, so the install-time report remains available later.
    exec > >(tee -a "$LOG") 2>&1
    say "checking the Bluetooth setup"
    for dll in $SHIM_DLLS; do
        if [ -f "$DIR/$dll" ]; then
            say "ok    $dll"
        else
            say "MISSING $DIR/$dll"
        fi
    done
    [ -x "$HELPER" ] || chmod +x "$HELPER" 2>/dev/null
    [ -f "$HELPER" ] || say "MISSING $HELPER"

    if deps_report; then
        say "ready -- start MyWhoosh from Bottles and pair your trainer in the game"
    else
        say "the game will run, but it will report Bluetooth as off until the above is fixed"
    fi
    exit 0
    ;;

install)
    clean_env
    exec > >(tee -a "$LOG") 2>&1
    install_game_shim
    exit 0
    ;;

start)
    clean_env
    # Bottles starts this in the game's directory, which an update replaces:
    # left there, every command after it would run in a deleted directory.
    cd "$DIR" || cd /
    # Rotate before starting, but only if we are the ones starting: a helper
    # already running holds the old file open, and renaming it underneath would
    # send the rest of its output to a file named .prev.
    if port_open; then
        say "a helper is already listening on 127.0.0.1:$PORT -- leaving it alone"
        update_game
        install_game_shim || notify "the Bluetooth shim assemblies could not be installed beside the game"
        exit 0
    fi

    # One log per run, with the previous one kept: the interesting failures
    # (a sensor that never appears) are read after quitting the game.
    [ -f "$LOG" ] && mv -f "$LOG" "$LOG.prev" 2>/dev/null
    say "log: $LOG"
    update_game
    install_game_shim || notify "the Bluetooth shim assemblies could not be installed beside the game"

    if ! shim_reachable; then
        notify "the managed shim assembly is missing from the game binary directory"
    fi

    if [ ! -f "$HELPER" ]; then
        notify "the Bluetooth helper is missing ($HELPER)"
        exit 0
    fi

    if ! deps_report >> "$LOG" 2>&1; then
        sed -n 's/^/  /p' "$LOG" >&2
        notify "Bluetooth support is not set up on this machine -- see $LOG"
        exit 0
    fi

    setsid nohup python3 "$HELPER" -v --port "$PORT" --adapter "$ADAPTER" \
        >> "$LOG" 2>&1 < /dev/null &
    echo $! > "$PIDFILE"

    # The shim retries the connection every 5 s, so a slow start is survivable;
    # waiting here is only so that a helper which dies immediately is reported
    # now rather than looking like a trainer that will not pair.
    for _ in $(seq 40); do
        port_open && { say "helper up on 127.0.0.1:$PORT (pid $(cat "$PIDFILE"))"; exit 0; }
        kill -0 "$(cat "$PIDFILE")" 2>/dev/null || break
        sleep 0.25
    done

    rm -f "$PIDFILE"
    notify "the Bluetooth helper failed to start -- see $LOG"
    tail -5 "$LOG" >&2 2>/dev/null
    exit 0
    ;;

stop)
    # Only stop a helper this launch script started.
    if [ -f "$PIDFILE" ]; then
        pid=$(cat "$PIDFILE")
        kill "$pid" 2>/dev/null && say "stopped the helper (pid $pid)"
        for _ in $(seq 20); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
        kill -9 "$pid" 2>/dev/null
        rm -f "$PIDFILE"
    fi
    exit 0
    ;;

*)
    echo "usage: $0 check|start|stop" >&2
    exit 0
    ;;
esac
