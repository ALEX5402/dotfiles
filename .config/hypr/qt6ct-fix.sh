#!/usr/bin/env bash
# DMS matugen deploys qt6ct pointing at the KDE .colors scheme with
# custom_palette=false, which qt6ct renders as the light Fusion palette.
# Point qt6ct/qt5ct back at the native matugen palette (dark).
# Runs as a matugen post_hook (see templates.qt6ctfix in
# ~/.config/matugen/config.toml) so wallpaper changes re-apply it.
for conf in "$HOME/.config/qt6ct/qt6ct.conf" "$HOME/.config/qt5ct/qt5ct.conf"; do
    [[ -f "$conf" ]] || continue
    dir="$(dirname "$conf")"
    sed -i "s|^color_scheme_path=.*|color_scheme_path=$dir/colors/matugen.conf|" "$conf"
    if grep -q '^custom_palette=' "$conf"; then
        sed -i 's|^custom_palette=.*|custom_palette=true|' "$conf"
    else
        sed -i '/^\[Appearance\]/a custom_palette=true' "$conf"
    fi
done
