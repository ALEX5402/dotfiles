#!/usr/bin/env python3
"""Generate the repo's single dependency list: dependency.txt

Reads dependencies/pacman-explicit.txt (and pacman-foreign.txt for the
AUR section) and writes dependency.txt at the repo root:

  - numbered sections (00-base-system ... 10-greeter-login) with plain
    package names, in install order — install-arch.sh installs them
    section by section with pacman; the AUR section is for paru
  - fonts are their own section (06-fonts)
  - trailing comment block: ScrollOverview plugin pin + DMS plugin
    lockfile summary (info only, not pacman targets)

Every explicit package lands in exactly one section (union verified).
adwaita-fonts is added to 06-fonts: it is a dependency-installed
package on the source machine but required for a fresh install.
Re-run after `collect_dotfiles.py` refreshes the master lists.
"""
import json
import pathlib
import subprocess

REPO = pathlib.Path(__file__).resolve().parent.parent
MASTER = REPO / "dependencies" / "pacman-explicit.txt"
FOREIGN = REPO / "dependencies" / "pacman-foreign.txt"
HOME = pathlib.Path.home()

GROUPS = {
    "00-base-system": """
        base base-devel sudo systemd-sysvcompat haveged logrotate
        man-db man-pages texinfo less nano nano-syntax-highlighting ex-vi-compat
        bash-completion diffutils perl ethtool mtools usbutils lsscsi sysfsutils
        dosfstools e2fsprogs btrfs-progs xfsprogs f2fs-tools jfsutils nilfs-utils ntfs-3g exfatprogs
        cryptsetup device-mapper lvm2 mdadm dmraid efibootmgr efitools os-prober grub dracut
        eos-dracut eos-hooks eos-hwtool endeavouros-keyring endeavouros-mirrorlist
        chaotic-keyring chaotic-mirrorlist cachyos-keyring cachyos-mirrorlist
        reflector pacman-contrib pkgfile downgrade linux-cachyos linux-cachyos-headers it87-dkms-git
        rebuild-detector hwdetect hwinfo dmidecode hdparm smartmontools sg3_utils
        b43-fwcutter wireless-regdb zram-generator linux linux-firmware linux-headers amd-ucode sof-firmware alsa-firmware
        bind inetutils netctl wget whois openssh ntp dnsmasq nss-mdns lsb-release which
    """,
    "01-hyprland": """
        hyprland xdg-desktop-portal-hyprland xdg-user-dirs xdg-utils uwsm
        wl-clipboard grim slurp wl-mirror xwayland-satellite archlinux-xdg-menu gnome-keyring
    """,
    "02-dms": """
        dux-shell dux-qt-runtime
    """,
    "03-theming": """
        qt5ct qt6ct adw-gtk-theme bibata-cursor-theme kimageformats
        beautysolar-icon-theme catppuccin-gtk-theme-mocha tokyonight-gtk-theme-git
    """,
    "04-audio-video": """
        wireplumber pipewire-alsa pipewire-jack pipewire-pulse alsa-plugins alsa-utils rtkit
        gst-plugin-pipewire gst-libav gst-plugins-bad gst-plugins-ugly gst-plugin-va
        vulkan-radeon mpv pavucontrol libdvdcss
    """,
    "05-network-bluetooth": """
        networkmanager networkmanager-openconnect networkmanager-openvpn iwd modemmanager xl2tpd
        bluez bluez-utils upower power-profiles-daemon firewalld firewall-applet accountsservice
        iptables nfs-utils usb_modeswitch gvfs gvfs-mtp
    """,
    "06-fonts": "",  # filled by pattern below
    "07-terminal-shell": """
        fish kitty fastfetch btop htop glances duf tldr plocate rsync unzip unrar lazygit
    """,
    "08-apps": """
        brave-origin-bin dolphin kate gwenview ark partitionmanager ayugram-desktop-git
        satty cava matugen tesseract-data-eng meld opencode inxi poppler-glib libgsf libopenraw
        s-nail dialog obs-studio obs-vaapi stacer
    """,
    "09-dev-build": """
        git cmake python python-defusedxml python-jinja python-packaging paru
    """,
    "10-greeter-login": """
        greetd
    """,
}

FONT_PREFIXES = ("ttf-", "otf-", "noto-fonts")
FONT_EXACT = {"adwaita-fonts", "cantarell-fonts"}


def is_font(pkg):
    return pkg.startswith(FONT_PREFIXES) or pkg in FONT_EXACT or pkg.endswith("-fonts")


def run(cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
        return r.stdout.strip() if r.returncode == 0 else ""
    except Exception:
        return ""


def main():
    master = [
        line.strip()
        for line in MASTER.read_text().splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]
    pkg_to_group = {}
    for group, names in GROUPS.items():
        for pkg in names.split():
            pkg_to_group[pkg] = group
    for pkg in master:
        if is_font(pkg):
            pkg_to_group[pkg] = "06-fonts"

    groups = {}
    for pkg in master:
        groups.setdefault(pkg_to_group.get(pkg, "99-other"), []).append(pkg)
    groups["06-fonts"] = sorted(set(groups.get("06-fonts", [])) | {"adwaita-fonts"})

    union = sorted(p for pkgs in groups.values() for p in pkgs)
    assert union == sorted(set(master) | {"adwaita-fonts"}), "section union != master list!"

    foreign = []
    if FOREIGN.exists():
        foreign = [
            line.strip()
            for line in FOREIGN.read_text().splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        ]

    src_dir = HOME / ".local/src/hyprland-scroll-overview"
    scroll_origin = run(["git", "-C", str(src_dir), "remote", "get-url", "origin"]) or \
        "https://github.com/yayuuu/hyprland-scroll-overview.git"
    scroll_commit = run(["git", "-C", str(src_dir), "rev-parse", "HEAD"]) or "(see scripts/build-scrolloverview.sh)"

    lock_lines = []
    lock_path = REPO / ".config/dms/plugins.lock.json"
    if lock_path.exists():
        try:
            lock = json.loads(lock_path.read_text())
            for pid, info in (lock.get("plugins") or {}).items():
                lock_lines.append(
                    f"#   {pid}: {info.get('repo')}"
                    + (f" path={info['path']}" if info.get("path") else "")
                    + f" @ {str(info.get('commit', ''))[:12]}"
                )
        except Exception:
            pass

    out = [
        "# dependency.txt - Arch Linux dependencies for these dotfiles, in install order.",
        "# Generated by scripts/categorize-deps.py from dependencies/pacman-explicit.txt.",
        "# install-arch.sh installs each numbered section below in order (pacman),",
        "# then the AUR section with paru. Plain lines = package names.",
        "",
    ]
    for group in sorted(groups):
        pkgs = sorted(groups[group])
        out.append(f"# === {group} ({len(pkgs)} packages) ===")
        out += pkgs
        out.append("")
    aur_pkgs = sorted(set(foreign) - set(master))
    if aur_pkgs:
        out.append(f"# === AUR ({len(aur_pkgs)} packages, install with paru/yay) ===")
        out += aur_pkgs
        out.append("")
    out += [
        "# === Plugins (info only, not pacman targets) ===",
        f"# ScrollOverview (Hyprland plugin, built from source): {scroll_origin}",
        f"#   commit {scroll_commit} - build with scripts/build-scrolloverview.sh",
        "# DMS plugins (restore exact revisions): dms plugins restore",
    ]
    out += lock_lines
    out.append("# Local DMS plugin included in this repo: hydeFx (.config/dms/plugins/hydeFx)")
    if pathlib.Path("/usr/local/bin/dms-greeter").exists():
        ver = run(["/usr/local/bin/dms-greeter", "version"]) or run(["/usr/local/bin/dms-greeter", "--version"])
        ver = ver.splitlines()[0] if ver else "installed"
        out.append(f"# DMS greeter (login screen): /usr/local/bin/dms-greeter [{ver}]"
                   " - install via AUR dux-greeter-bin or release binary, see README step 8")
    out.append("")

    target = REPO / "dependency.txt"
    target.write_text("\n".join(out))

    # old split outputs are superseded by dependency.txt
    import shutil
    shutil.rmtree(REPO / "dependencies" / "groups", ignore_errors=True)
    for stale in ("font-packages.txt", "scrolloverview.txt"):
        (REPO / "dependencies" / stale).unlink(missing_ok=True)

    total = sum(len(v) for v in groups.values())
    print(f"wrote {target} ({total} pacman packages in {len(groups)} sections"
          + (f", {len(aur_pkgs)} AUR" if aur_pkgs else "") + ")")
    print("OK: union verified against pacman-explicit.txt")


if __name__ == "__main__":
    main()
