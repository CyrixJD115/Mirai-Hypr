#!/usr/bin/env bash
# Mirai-Hypr on an installed Arch Linux, from one line:
#
#   curl -fsSL https://raw.githubusercontent.com/CyrixJD115/Mirai-Hypr/main/get.sh | bash
#
# Fetches Mirai into ~/.local/share/mirai-hypr/source and starts its installer,
# which shows a plan and asks before it changes anything. The same line updates
# it later. Pass options on with: | bash -s -- --check
set -euo pipefail

stop() { printf '\n  %s\n' "$*" >&2; exit 1; }

# In a function: a download that broke off halfway runs nothing.
main() {
    local repo=${MIRAI_REPO:-https://github.com/CyrixJD115/Mirai-Hypr.git}
    local home=${MIRAI_SOURCE:-${XDG_DATA_HOME:-$HOME/.local/share}/mirai-hypr/source}
    local ID='' tool missing=()

    if [[ -r /etc/os-release ]]; then . /etc/os-release; fi
    [[ $ID == arch && -f /etc/arch-release ]] || stop 'Mirai-Hypr is for Arch Linux itself.'
    [[ ! -e /run/archiso ]] || stop 'Boot your installed Arch first. This is the live medium.'
    [[ $EUID != 0 ]] || stop 'Run this as your own user, without sudo.'

    for tool in git python3; do
        command -v "$tool" >/dev/null || missing+=("${tool%3}")
    done
    if ((${#missing[@]})); then
        printf '\n  First it needs: %s\n  This upgrades the whole system: sudo pacman -Syu --needed %s\n' "${missing[*]}" "${missing[*]}"
        # The script itself comes in on stdin, so ask the terminal.
        if ! { : </dev/tty; } 2>/dev/null; then stop 'Run that, then this line again.'; fi
        read -rp '  Do that now? [y/N]  ' tool </dev/tty
        [[ $tool == [yY]* ]] || stop 'Nothing was changed.'
        sudo pacman -Syu --needed "${missing[@]}" </dev/tty
    fi

    if [[ -e $home ]]; then
        [[ -e $home/.git && $(git -C "$home" remote get-url origin 2>/dev/null) == "$repo" ]] || stop "There is another folder at $home. Move it away first."
        # The installer looks after Fyzen Explorer, a submodule.
        [[ -z $(git -C "$home" status --porcelain --ignore-submodules=all) ]] || stop "There are changes of your own in $home. Commit or remove them first."
        printf '\n  Looking for what is new…\n'
        git -C "$home" pull --quiet --ff-only || stop "Could not update $home."
    else
        printf '\n  Fetching Mirai…\n'
        mkdir -p "${home%/*}"
        git clone --quiet --depth 1 "$repo" "$home" || stop 'Could not fetch it.'
    fi

    if { : </dev/tty; } 2>/dev/null; then
        exec "$home/install.sh" "$@" </dev/tty
    fi
    exec "$home/install.sh" "$@"
}

main "$@"
