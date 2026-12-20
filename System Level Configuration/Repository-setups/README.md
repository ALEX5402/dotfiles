# CachyOS Repository Installation Guide

This guide adds **only the base CachyOS repository** (`[cachyos]`) to an Arch-based system, plus optional Chaotic-AUR setup.

The architecture-specific `cachyos-v3` and `cachyos-v4` repositories are intentionally **not** used: no CPU feature detection is performed, and no optimized repos are enabled. The old `pacman-6.1.0-7` package from the original guide is also skipped, since it would downgrade a current pacman (7.x).

## Table of Contents

1. [Adding CachyOS Repository](#1-adding-cachyos-repository)
   - [Option 1: Included Script](#option-1-included-script)
   - [Option 2: Manual Installation](#option-2-manual-installation)
2. [Setting Up Chaotic-AUR](#2-setting-up-chaotic-aur)
3. [Conclusion](#3-conclusion)
4. [Additional Resources](#4-additional-resources)

## 1. Adding CachyOS Repository

### Option 1: Included Script

`add-cachyos.sh` does everything below in one step. Run it from this directory:

```bash
chmod +x ./add-cachyos.sh
./add-cachyos.sh
```

The script will prompt for `sudo` if you are not root. It:

- imports and locally signs the CachyOS key `F3B607488DB35A47`,
- installs `cachyos-keyring` and `cachyos-mirrorlist` (base versions only),
- backs up `/etc/pacman.conf` before editing it,
- appends `[cachyos]` with the base mirrorlist, unless it is already present,
- runs `pacman -Sy`.

It is safe to re-run: an existing `[cachyos]` entry is left untouched.

### Option 2: Manual Installation

1. Install the CachyOS keyring:
   ```bash
   sudo pacman-key --recv-keys F3B607488DB35A47 --keyserver keyserver.ubuntu.com
   sudo pacman-key --lsign-key F3B607488DB35A47
   ```

2. Install the required packages (no `cachyos-v3-mirrorlist` or `cachyos-v4-mirrorlist`, and no downgraded pacman):
   ```bash
   sudo pacman -U 'https://mirror.cachyos.org/repo/x86_64/cachyos/cachyos-keyring-20240331-1-any.pkg.tar.zst' \
                  'https://mirror.cachyos.org/repo/x86_64/cachyos/cachyos-mirrorlist-27-1-any.pkg.tar.zst'
   ```

3. Append the following to `/etc/pacman.conf`:
   ```plaintext
   [cachyos]
   Include = /etc/pacman.d/cachyos-mirrorlist
   ```

4. Sync the package databases:
   ```bash
   sudo pacman -Sy
   ```

> **Note:** Neither option detects CPU support for x86-64-v3/v4 or enables those optimized repositories. Only the generic `[cachyos]` repository is configured. If you want CachyOS builds preferred when package versions are identical, move the `[cachyos]` block above `[core]` in `/etc/pacman.conf`.

## 2. Setting Up Chaotic-AUR

If you want to start using Chaotic-AUR or just need to copy the setup commands, this is the right place for you.

1. Retrieve the primary key to enable the installation of the keyring and mirror list:
   ```bash
   pacman-key --recv-key 3056513887B78AEB --keyserver keyserver.ubuntu.com
   pacman-key --lsign-key 3056513887B78AEB
   ```

2. Install the Chaotic-AUR keyring and mirror list:
   ```bash
   pacman -U 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-keyring.pkg.tar.zst'
   pacman -U 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-mirrorlist.pkg.tar.zst'
   ```

3. Append the following to `/etc/pacman.conf`:
   ```plaintext
   [chaotic-aur]
   Include = /etc/pacman.d/chaotic-mirrorlist
   ```

## 3. Conclusion

By following this guide, you should have added the base CachyOS repository (without the v3/v4 architecture-specific repositories) and optionally set up Chaotic-AUR. If you encounter any issues or have questions, please refer to the documentation or seek assistance from the community.

## 4. Additional Resources

For more information on adding the CachyOS repository, visit: [CachyOS Wiki](https://wiki.cachyos.org/cachyos_repositories/how_to_add_cachyos_repo/)

For more information on Chaotic-AUR, visit: [Chaotic-AUR Documentation](https://aur.chaotic.cx/docs)
