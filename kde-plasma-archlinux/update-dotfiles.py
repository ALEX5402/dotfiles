#!/usr/bin/env python3

"""
==============================================================================
 High-Precision Dotfiles Synchronization Script
 Updates ONLY existing tracked files in the repo from ~/.config and ~/.local.
 Uses SHA-256 content hashing to ensure files are only written when changed.
 Moves standalone files from Configs/ into Extra-files/ to keep Configs/ clean.
 Excludes sensitive files (keys, tokens, history, logs, credentials, etc.).
 DOES NOT commit or push to Git.
==============================================================================
"""

import fnmatch
import hashlib
import os
import shutil
import subprocess
import sys
from pathlib import Path

# Base Directory Configurations
REPO_DIR = Path(__file__).resolve().parent
CONFIG_DIR = Path.home() / ".config"
LOCAL_DIR = Path.home() / ".local"

# Sensitive / Transient File Exclusion Patterns
EXCLUDE_PATTERNS = [
    "*.log",
    "*history*",
    "*.key",
    "*.pem",
    "*.crt",
    "*id_rsa*",
    "*id_ed25519*",
    "*secret*",
    "*token*",
    "*credential*",
    "*.env",
    "*.kdbx",
    ".git*",
    "*Cache*",
    "*cache*",
    "*.tmp",
    "gvhistory*",
]

# Tracked subdirectories in Local/share
VALID_LOCAL_SHARE_ITEMS = {
    "bin",
    "color-schemes",
    "gwenview",
    "kio",
    "konsole",
    "kxmlgui5",
}

# Items to keep in Configs/ (App directories + Core Plasma DE configs)
KEEP_IN_CONFIGS = {
    "bat",
    "fastfetch",
    "fd",
    "fish",
    "fontconfig",
    "fuzzel",
    "htop",
    "inkscape",
    "kate",
    "kitty",
    "mpv",
    "nwg-look",
    "pipewire",
    "pulse",
    "qt5ct",
    "qt6ct",
    "xdg-desktop-portal",
    "xsettingsd",
    "zed",
    "kdeglobals",
    "kwinrc",
    "kwinrulesrc",
    "kglobalshortcutsrc",
    "plasma-org.kde.plasma.desktop-appletsrc",
    "starship.toml",
}


def compute_sha256(filepath: Path) -> str:
    """Compute SHA-256 hash of a file efficiently."""
    hasher = hashlib.sha256()
    try:
        with open(filepath, "rb") as f:
            while chunk := f.read(65536):
                hasher.update(chunk)
        return hasher.hexdigest()
    except Exception:
        return ""


def is_sensitive(path: Path) -> bool:
    """Check if a file or directory matches sensitive/transient patterns."""
    name = path.name
    path_str = str(path)
    for pattern in EXCLUDE_PATTERNS:
        if fnmatch.fnmatch(name, pattern) or fnmatch.fnmatch(path_str, f"*{pattern}*"):
            return True
    return False


def cleanup_local_share():
    """Remove untracked accidentally copied items from Local/share."""
    local_share = REPO_DIR / "Local" / "share"
    if not local_share.is_dir():
        return

    for item in local_share.iterdir():
        if item.name not in VALID_LOCAL_SHARE_ITEMS:
            print(f"[CLEANUP] Removing untracked Local/share item: {item.name}")
            if item.is_dir():
                shutil.rmtree(item, ignore_errors=True)
            else:
                try:
                    item.unlink()
                except OSError:
                    pass


def reorganize_standalone_files():
    """Move standalone config files from Configs/ into Extra-files/."""
    configs_dir = REPO_DIR / "Configs"
    extra_dir = REPO_DIR / "Extra-files"
    extra_dir.mkdir(exist_ok=True)

    if not configs_dir.is_dir():
        return

    moved = 0
    for item in list(configs_dir.iterdir()):
        if item.name in KEEP_IN_CONFIGS:
            continue

        if item.is_file():
            dest = extra_dir / item.name
            print(f"[REORGANIZE] Moving to Extra-files/: {item.name}")
            shutil.move(str(item), str(dest))
            moved += 1

    if moved > 0:
        print(f"[REORGANIZE] Reorganized {moved} standalone files to Extra-files/.")


def sync_existing_files(sys_base: Path, repo_base: Path, label: str) -> dict:
    """
    Traverse existing files in repo_base and update them from sys_base
    if content has changed (verified via SHA-256 hash).
    """
    stats = {"updated": 0, "unchanged": 0, "skipped": 0, "excluded": 0}

    if not repo_base.is_dir():
        return stats

    print(f"\n--- Syncing {label} ---")

    for repo_file in sorted(repo_base.rglob("*")):
        if not repo_file.is_file():
            continue

        rel_path = repo_file.relative_to(repo_base)
        sys_file = sys_base / rel_path

        if is_sensitive(sys_file):
            print(f"[EXCLUDE] Sensitive file skipped: {rel_path}")
            stats["excluded"] += 1
            continue

        if not sys_file.is_file():
            print(f"[SKIP] System file missing: {sys_file}")
            stats["skipped"] += 1
            continue

        # Check hashes before writing
        sys_hash = compute_sha256(sys_file)
        repo_hash = compute_sha256(repo_file)

        if sys_hash != repo_hash:
            try:
                shutil.copy2(sys_file, repo_file)
                print(f"[UPDATED] {label}/{rel_path}")
                stats["updated"] += 1
            except Exception as e:
                print(f"[ERROR] Could not copy {rel_path}: {e}")
        else:
            stats["unchanged"] += 1

    return stats


def refresh_package_dumps():
    """Dump pacman packages into repository package list files."""
    if not shutil.which("pacman"):
        return

    print("\n--- Refreshing Package Dumps ---")

    # pacman -Qs
    try:
        res1 = subprocess.run(
            ["pacman", "-Qs"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True
        )
        info_file = REPO_DIR / "packages-with-info.txt"
        if not info_file.exists() or info_file.read_text(encoding="utf-8", errors="replace") != res1.stdout:
            info_file.write_text(res1.stdout, encoding="utf-8")
            print("[UPDATED] packages-with-info.txt")
        else:
            print("[UNCHANGED] packages-with-info.txt")
    except Exception as e:
        print(f"[WARN] Failed to dump pacman -Qs: {e}")

    # pacman -Qqe
    try:
        res2 = subprocess.run(
            ["pacman", "-Qqe"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True
        )
        dump_file = REPO_DIR / "current-packages-dump.txt"
        if not dump_file.exists() or dump_file.read_text(encoding="utf-8", errors="replace") != res2.stdout:
            dump_file.write_text(res2.stdout, encoding="utf-8")
            print("[UPDATED] current-packages-dump.txt")
        else:
            print("[UNCHANGED] current-packages-dump.txt")
    except Exception as e:
        print(f"[WARN] Failed to dump pacman -Qqe: {e}")


def main():
    print("==========================================")
    print(" High-Precision Dotfiles Synchronization")
    print(f" Repo Path:   {REPO_DIR}")
    print(f" Config Path: {CONFIG_DIR}")
    print(f" Local Path:  {LOCAL_DIR}")
    print("==========================================")

    # Step 1: Cleanup untracked items in Local/share
    cleanup_local_share()

    # Step 2: Reorganize standalone config files to Extra-files/
    reorganize_standalone_files()

    total_stats = {"updated": 0, "unchanged": 0, "skipped": 0, "excluded": 0}

    # Step 3: Sync target directories
    for sys_root, repo_root, label in [
        (CONFIG_DIR, REPO_DIR / "Configs", "Configs"),
        (CONFIG_DIR, REPO_DIR / "Extra-files", "Extra-files"),
        (LOCAL_DIR, REPO_DIR / "Local", "Local"),
    ]:
        s = sync_existing_files(sys_root, repo_root, label)
        for k in total_stats:
            total_stats[k] += s[k]

    # Step 4: Refresh package dumps
    refresh_package_dumps()

    print("\n==========================================")
    print(" Synchronization Summary:")
    print(f"  • Files Updated:   {total_stats['updated']}")
    print(f"  • Files Unchanged: {total_stats['unchanged']}")
    print(f"  • Files Skipped:   {total_stats['skipped']}")
    print(f"  • Files Excluded:  {total_stats['excluded']}")
    print("==========================================")
    print(" Synchronization complete! No git commit or push was performed.")


if __name__ == "__main__":
    main()
