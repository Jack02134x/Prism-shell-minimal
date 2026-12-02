#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'HELP'
Install Minimalistic Prism from this checkout.

Usage: ./install.sh [options]
  --no-packages   Skip Arch packages and AUR setup.
  --no-aur        Skip yay and video wallpaper support from the AUR.
  --no-services   Skip enabling Bluetooth, NetworkManager, and audio services.
  --no-hypr       Skip Hyprland configuration and autostart.
  --binds         Install sample shortcuts into an existing Hyprland config.
  --no-binds      Skip sample shortcuts, including on a fresh setup.
  --no-theme      Skip Matugen configuration.
  --replace       Back up an existing Quickshell directory and keep its settings.
  --dry-run       Show the installation plan.
  -h, --help   Show this help.
HELP
}

fail() { printf '%s\n' "$*" >&2; exit 1; }

packages=true
aur=true
services=true
hypr=true
binds=auto
theme=true
replace=false
dry_run=false
for arg in "$@"; do
    case "$arg" in
        --packages) packages=true ;;
        --no-packages) packages=false ;;
        --no-aur) aur=false ;;
        --no-services) services=false ;;
        --no-hypr) hypr=false ;;
        --binds) binds=yes ;;
        --no-binds) binds=no ;;
        --no-theme) theme=false ;;
        --replace) replace=true ;;
        --dry-run|-n) dry_run=true ;;
        --help|-h) usage; exit 0 ;;
        *) fail "Unknown option: $arg" ;;
    esac
done

((EUID != 0)) || fail "Run this installer as your regular desktop user."
source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
destination="$config_home/quickshell"
installed=false
hypr_config="$config_home/hypr/hyprland.lua"
matugen_config="$config_home/matugen/config.toml"

run() {
    if "$dry_run"; then
        printf 'Would run'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

put_block() {
    local file=$1 comment=$2 body=$3 initial=${4:-} draft backup
    local begin="$comment >>> minimalistic-prism >>>"
    local end="$comment <<< minimalistic-prism <<<"
    if "$dry_run"; then
        printf 'Would configure %s\n' "$file"
        return
    fi
    [[ ! -L "$file" ]] || fail "Add the integration manually to the target of $file."
    mkdir -p -- "$(dirname -- "$file")"
    draft=$(mktemp "$file.tmp-XXXXXX")
    if [[ -f "$file" ]]; then
        awk -v begin="$begin" -v end="$end" '
            $0 == begin { if (skip) exit 1; skip = 1; next }
            $0 == end { if (!skip) exit 1; skip = 0; next }
            !skip { text[++n] = $0 }
            END {
                if (skip) exit 1
                while (n && text[n] == "") n--
                for (i = 1; i <= n; i++) print text[i]
            }
        ' "$file" >"$draft" || { rm -f -- "$draft"; fail "Invalid installer markers in $file."; }
    elif [[ -n "$initial" ]]; then
        printf '%s\n' "$initial" >"$draft"
    fi
    if [[ -s "$draft" ]]; then printf '\n' >>"$draft"; fi
    printf '%s\n%s\n%s\n' "$begin" "$body" "$end" >>"$draft"
    if [[ -f "$file" ]]; then
        if cmp -s -- "$file" "$draft"; then
            rm -- "$draft"
            return
        fi
        backup=$(mktemp "$file.bak-XXXXXX")
        cp -p -- "$file" "$backup"
        chmod --reference="$file" "$draft"
        printf 'Backed up %s to %s\n' "$file" "$backup"
    fi
    mv -T -- "$draft" "$file"
}
[[ -f "$source_dir/shell.qml" && -f "$source_dir/hypr/minimal-binds.lua" ]] ||
    fail "Run this installer from a complete Minimalistic Prism checkout."

if [[ -d "$destination" && "$source_dir" -ef "$destination" ]]; then
    installed=true
elif [[ -L "$destination" || ( -e "$destination" && ! -d "$destination" ) ]]; then
    fail "Choose a different XDG_CONFIG_HOME or move the existing path at $destination."
elif [[ -d "$destination" ]] && ! "$replace"; then
    fail "A Quickshell config already exists at $destination. Use --replace to back it up and install."
fi

if "$hypr"; then
    [[ ! -L "$hypr_config" ]] || fail "Use --no-hypr and add the integration manually to the target of $hypr_config."
    if [[ ! -f "$hypr_config" && -e "$config_home/hypr/hyprland.conf" ]]; then
        fail "Migrate the existing hyprland.conf to Lua or rerun with --no-hypr."
    fi
fi
if "$theme"; then
    [[ ! -L "$matugen_config" ]] || fail "Use --no-theme and configure the palette template at the target of $matugen_config."
fi

arch_packages=(
    hyprland quickshell qt6-wayland qt6-svg qt6-imageformats
    awww matugen hyprlock wl-clipboard cliphist grim imagemagick hyprpicker
    wf-recorder ffmpeg brightnessctl libnotify curl
    pipewire wireplumber python networkmanager bluez upower
    kitty thunar xdg-utils ttf-nerd-fonts-symbols ttf-jetbrains-mono-nerd
    noto-fonts noto-fonts-emoji breeze-icons
)

if "$packages"; then
    if ! "$dry_run"; then
        command -v pacman >/dev/null || fail "Arch package setup requires Pacman. Use --no-packages on other distributions."
    fi
    if ! pacman -Q pulseaudio >/dev/null 2>&1; then
        arch_packages+=(pipewire-pulse)
    fi
    if "$aur"; then
        arch_packages+=(base-devel git)
    fi
    run sudo pacman -S --needed "${arch_packages[@]}"

    if "$aur"; then
        helper=""
        for candidate in yay paru; do
            if command -v "$candidate" >/dev/null; then helper=$candidate; break; fi
        done
        if [[ -z "$helper" ]]; then
            helper=yay
            if "$dry_run"; then
                printf '%s\n' 'Would clone yay from the AUR and build it with makepkg -si as the desktop user.'
            else
                build_dir=$(mktemp -d)
                (
                    trap 'rm -rf -- "$build_dir"' EXIT
                    git clone --depth 1 https://aur.archlinux.org/yay.git "$build_dir/yay"
                    cd -- "$build_dir/yay"
                    makepkg -si
                )
            fi
        fi
        run "$helper" -S --needed mpvpaper
    fi
fi

if "$services"; then
    run sudo systemctl enable --now bluetooth.service
    if systemctl is-active --quiet systemd-networkd.service ||
        systemctl is-active --quiet connman.service ||
        systemctl is-active --quiet iwd.service; then
        if ! systemctl is-active --quiet NetworkManager.service; then
            printf '%s\n' 'Found an active network service. Keeping it in place. The shell Wi-Fi controls require NetworkManager.'
        fi
    else
        run sudo systemctl enable --now NetworkManager.service
    fi

    audio_units=(pipewire.socket wireplumber.service)
    if ! pacman -Q pulseaudio >/dev/null 2>&1; then
        audio_units+=(pipewire-pulse.socket)
    fi
    if "$dry_run" || systemctl --user show-environment >/dev/null 2>&1; then
        run systemctl --user enable --now "${audio_units[@]}"
    else
        printf 'Run systemctl --user enable --now %s once logged into your user session.\n' "${audio_units[*]}"
    fi
fi

if "$installed"; then
    printf 'Shell files are already in %s\n' "$destination"
elif "$dry_run"; then
    printf 'Would install shell files in %s\n' "$destination"
    if [[ -d "$destination" ]]; then
        printf 'Would back up the existing directory and carry over config.json, .state, and local.\n'
    fi
else
    mkdir -p -- "$config_home"
    staging=$(mktemp -d "$config_home/.minimalistic-prism.XXXXXX")
    backup=""
    trap 'if [[ -n $backup && ! -e $destination ]]; then mv -T -- "$backup/quickshell" "$destination"; fi; rm -rf -- "$staging"' EXIT

    # Copy only distribution files. A checkout can also be someone's live config.
    cp -a -- "$source_dir"/*.qml "$source_dir"/Search.js "$source_dir"/KeybindDescriptions.js \
        "$source_dir"/{common,docs,hypr,matugen,modules,scripts,services,shaders,widgets} \
        "$source_dir"/{.gitignore,README.md,action_commands.md,install.sh} "$staging/"

    if [[ -d "$destination" ]]; then
        for entry in config.json .state local; do
            if [[ -e "$destination/$entry" || -L "$destination/$entry" ]]; then
                cp -a -- "$destination/$entry" "$staging/"
            fi
        done
        backup=$(mktemp -d "$config_home/quickshell.bak-XXXXXX")
        mv -T -- "$destination" "$backup/quickshell"
    fi

    mv -T -- "$staging" "$destination"
    printf 'Installed Minimalistic Prism in %s\n' "$destination"
    if [[ -n "$backup" ]]; then
        printf 'Previous configuration saved in %s/quickshell\n' "$backup"
    fi
fi

if "$hypr"; then
    fresh=false
    if [[ ! -f "$hypr_config" ]]; then
        fresh=true
    elif grep -Fxq -- '-- Minimalistic Prism starter' "$hypr_config"; then
        fresh=true
    fi
    starter=""
    if [[ $fresh == true && ! -e "$hypr_config" ]]; then
        if "$dry_run"; then
            printf 'Would install a starter config in %s\n' "$hypr_config"
        else
            starter=$(<"$destination/hypr/minimal-starter.lua")
        fi
    fi
    integration='local prism_config = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/quickshell"
dofile(prism_config .. "/hypr/minimal-autostart.lua")'
    if [[ $binds == yes || ( $binds == auto && $fresh == true ) ]]; then
        integration+=$'\ndofile(prism_config .. "/hypr/minimal-binds.lua")'
    elif [[ $binds == auto ]] && [[ -f "$hypr_config" ]] && grep -Fxq 'dofile(prism_config .. "/hypr/minimal-binds.lua")' "$hypr_config"; then
        integration+=$'\ndofile(prism_config .. "/hypr/minimal-binds.lua")'
    fi
    put_block "$hypr_config" '--' "$integration" "$starter"
fi

if "$theme"; then
    if "$dry_run"; then
        printf 'Would register the shell palette template in %s\n' "$matugen_config"
    elif command -v python3 >/dev/null; then
        template=$(python3 - "$destination" <<'PYTHON'
import json
import sys

root = sys.argv[1]
print("[templates.minimalistic-prism]")
print("input_path =", json.dumps(root + "/matugen/prism-colors.lua", ensure_ascii=False))
print("output_path =", json.dumps(root + "/.state/colors.lua", ensure_ascii=False))
PYTHON
)
        put_block "$matugen_config" '#' "$template"
    else
        fail "Install Python 3 to configure Matugen, or rerun with --no-theme."
    fi
fi

run mkdir -p -- "$HOME/Pictures/Wallpapers" "$HOME/Pictures/Screenshots" \
    "$HOME/Videos/Wallpapers" "$HOME/Videos/Recordings"

printf '\nStart Hyprland to load the integration, or run qs --no-duplicate in an existing session.\n'
printf 'See %s/README.md for the available shortcuts.\n' "$destination"
