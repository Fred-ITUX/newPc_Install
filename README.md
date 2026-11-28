# 🖥️ newPc_Install

![Bash](https://img.shields.io/badge/bash-5-4EAA25?logo=gnubash&logoColor=white)
![Distro](https://img.shields.io/badge/distro-Fedora%2045-51A2DA?logo=fedora&logoColor=white)
![Desktop](https://img.shields.io/badge/desktop-KDE%20Plasma-1D99F3?logo=kde&logoColor=white)

**Date**: 2026_11_28

Turns a fresh Fedora KDE install into the full desktop in two runs: packages first, then scripts, bash modules, services and theme.

> 🐧 Looking for the old Linux Mint 22.1 / GNOME version? It is frozen under the tag
> [`mint-gnome-final`](../../tree/mint-gnome-final) and is no longer maintained.

```text
newPc_Install/
├── 🚀 newPc/setup.sh            launch platform: the ONLY place where sudo is typed
├── 📦 newPc/newPc_Install.sh    run 1: packages, one at a time, failures recorded
├── ⚙️ newPc/newPc_Scripts.sh    run 2: user scripts, configs and services
├── 🎨 newPc/theme_updater.sh    theme, sourced by setup.sh
└── 🐚 bash/                     bash_common, bash_completion, bash_functions, bash_profile, bashrc
```

## ✅ Requirements

- Fedora KDE edition, freshly installed (Plasma and its login manager are already there)
- Network access
- About **20 GB** free on `/`: run 1 aborts if there is less
- A reboot at the end (automatic when everything succeeded)

## 📥 Clone

```bash
cloneRepo(){
    local repo="https://github.com/Fred-ITUX/newPc_Install"

    echo -e "\n\t > Starting $(date "+%A %F %H:%M:%S")"

    echo -e "\nChecking internet connectivity, the script will abort if the system results offline."

    timeout 10 getent hosts fedoraproject.org >/dev/null || { echo "[ERROR] No network. Aborting."; return 1; }

    echo -e "\nSystem online, continuing\n"


    #### Install git if not already present
    command -v git >/dev/null || sudo dnf install -y git || { echo "[ERROR] Git install failed"; return 1; }


    #### Clone repo script && script exec
    repoPath="$HOME/Github/newPc_Install"

    if [ -d "$repoPath" ]; then
        echo -e "[WARNING]: folder $repoPath already present. \n\nChoose what to do now? \n\t'yes'\t> use it as is \n\t'no'\t> stop execution  \n\t'pull'\t> update the local folder \n\t'rm'\t> purge the current folder and re-clone\n"
        read -p "Answer: " ans

        ans=$( printf '%s' "$ans" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | tr '[:upper:]' '[:lower:]' )

        case "$ans" in

            "yes"|"y") echo "Continuing with local version" ;;
            "no"|"n") echo "Aborting execution"; return 0 ;;

            "pull") echo "Updating local folder"
                    git -C "$repoPath" fetch || { echo "[ERROR] git failed to execute fetch, exiting"; return 1; }
                    git -C "$repoPath" pull  || { echo "[ERROR] git failed to execute pull, exiting"; return 1; }
                    ;;

            "rm") echo "Removing local version and cloning"
                  rm -rf "$repoPath" || { echo "[ERROR] failed to remove the folder $repoPath"; return 1; }
                  git clone --depth 1 "$repo" "$repoPath" || { echo "[ERROR] failed to clone the repo"; return 1; }
                  ;;

            *) echo "Not a valid option selected, exiting"; return 1 ;;
        esac

    else
        mkdir -p "$HOME/Github"
        echo "Cloning the repo: $repo into $repoPath"
        git clone "$repo" "$repoPath" || { echo "[ERROR] failed to clone the repo"; return 1; }
    fi

    echo -e "\n > Function terminated correctly\n"
}
```

```bash
cloneRepo || { echo "[ERROR] function terminated with an error"; }
```

## 📦 Run 1: install

```bash
if [ -f "$HOME/Github/newPc_Install/newPc/setup.sh" ] && [ -f "$HOME/Github/newPc_Install/newPc/newPc_Install.sh" ]; then
    sudo "$HOME/Github/newPc_Install/newPc/setup.sh" "newPc_Install.sh"
else
    echo -e "Script(s) not found:\n$HOME/Github/newPc_Install/newPc/setup.sh\n$HOME/Github/newPc_Install/newPc/newPc_Install.sh"
fi
```

What it does, in order:

1. **Update**: `dnf upgrade --refresh`, then autoremove. The run stops here if this fails.
2. **RPM Fusion** (free + nonfree): needed for the full `ffmpeg` and for `unrar`. The run stops if this fails.
3. **ffmpeg**: swaps Fedora's `ffmpeg-free` for the full RPM Fusion build.
4. **dnf apps**: one package at a time, so a failure is recorded and the rest continue.
5. **Flatpak apps**: Flathub remote, then one app at a time.
6. **Purge** of pre-installed apps that are replaced or unused (Dolphin, Firefox, LibreOffice, the KDE PIM suite, KDE Connect, Discover, CUPS and others). Removing `avahi` is deliberately not on the list: on Fedora it would also remove Plasma, so it is disabled in run 2 instead.
7. **Final update and cleanup**, a summary of installed and failed packages, and disk space used.

Everything is logged to `~/newPc_<date>.log`. If every step succeeded the machine reboots after 15 s; otherwise you are asked whether to reboot.

## ⚙️ Run 2: setup

Launch it after run 1 has finished.

```bash
if [ -f "$HOME/Github/newPc_Install/newPc/setup.sh" ] && [ -f "$HOME/Github/newPc_Install/newPc/newPc_Scripts.sh" ]; then
    sudo "$HOME/Github/newPc_Install/newPc/setup.sh" "newPc_Scripts.sh"
else
    echo -e "Script(s) not found:\n$HOME/Github/newPc_Install/newPc/setup.sh\n$HOME/Github/newPc_Install/newPc/newPc_Scripts.sh"
fi
```

## 🔐 Privilege model

- **One sudo.** `sudo ./setup.sh <script.sh>` is the only elevated call. `setup.sh` and the child script run as root, so there are no further password prompts.
- **Root stays out of the user's home.** Root keeps its own `HOME` and environment; anything that touches the user's home or the KDE session goes through `asUser`.
- **No manual runs.** `newPc_Install.sh`, `newPc_Scripts.sh` and `theme_updater.sh` expect the environment and helper functions that `setup.sh` exports. Launched directly, they stop with an error.