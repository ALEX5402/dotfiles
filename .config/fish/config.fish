## Set values
# Hide welcome message & ensure we are reporting fish as shell
set fish_greeting
set VIRTUAL_ENV_DISABLE_PROMPT "1"
set -x MANPAGER "sh -c 'col -bx | bat -l man -p'"
set -x SHELL /usr/bin/fish

# Secrets (API keys, tokens, gitset emails/signing keys) live in secrets.fish (chmod 600,
# not committed) — sourced near the top so gitset's startup activation can use them
test -f ~/.config/fish/secrets.fish; and source ~/.config/fish/secrets.fish


## Export variable need for qt-theme
if type "qtile" >> /dev/null 2>&1
   set -x QT_QPA_PLATFORMTHEME "qt5ct"
end 

#youtubedl fix
function ytd
    yt-dlp $argv
end

# (__done plugin is not installed, so its settings were removed;
#  reinstall https://github.com/franciscolourenco/done to use them)

#for btop
export LANG=en_US.UTF-8
export LC_ALL=en_US.UTF-8

# set -gx PATH $HOME/Android/Sdk/ndk/26.1.10909125 $PATH

# Add ~/.local/bin to PATH
if test -d ~/.local/bin
    if not contains -- ~/.local/bin $PATH
        set -p PATH ~/.local/bin
    end
end

# Add ~/.cargo/bin to PATH
if test -d ~/.cargo/bin
    if not contains -- ~/.cargo/bin $PATH
        set -p PATH ~/.cargo/bin
    end
end


if test -d /opt/android-ndk
    if not contains -- /opt/android-ndk $PATH
        set -p PATH /opt/android-ndk
    end
end

# Add depot_tools to PATH
if test -d ~/Applications/depot_tools
    if not contains -- ~/Applications/depot_tools $PATH
        set -p PATH ~/Applications/depot_tools
    end
end


function gitset --description "Set github username and ssh key based on repo remote or argument"
    set -l profile ""
    set -l auto 0

    # Defaults so quoted comparisons below never expand to zero arguments
    set -q __gitset_last_root; or set -g __gitset_last_root ""
    set -q __gitset_last_profile; or set -g __gitset_last_profile ""
    set -q __gitset_loaded_key; or set -g __gitset_loaded_key ""

    # Internal: --auto is used by the PWD hook; it applies silently & only once per repo
    if test (count $argv) -gt 0; and test "$argv[1]" = "--auto"
        set auto 1
        set argv $argv[2..-1]
    end

    # 1. Manual argument (gitset 1 or gitset 2), else auto-detect from the repo remote
    if test (count $argv) -gt 0
        if test "$argv[1]" = "1"
            set profile "ArtRuntime"
        else if test "$argv[1]" = "2"
            set profile "alex5402"
        else
            echo "Invalid argument. Use '1' for ArtRuntime or '2' for alex5402."
            return 1
        end
    else
        # Check if we are inside a git repository
        if not git rev-parse --is-inside-work-tree >/dev/null 2>&1
            if test $auto -eq 1
                return 0
            end
            return 1
        end

        # Get the remote origin URL
        set -l remote_url (git remote get-url origin 2>/dev/null)

        if test -z "$remote_url"
            if test $auto -eq 1
                return 0
            end
            echo "repo git configs are missing"
            return 1
        end

        # Extract the username from the GitHub URL (SSH, HTTPS, custom github.* aliases)
        set -l repo_user (string replace -r '^.*github\.[^:/]+[:/]([^/]+).*$' '$1' "$remote_url")

        if string match -iq "ArtRuntime" -- "$repo_user"
            set profile "ArtRuntime"
        else if string match -iq "alex5402" -- "$repo_user"
            set profile "alex5402"
        else
            # Someone else's repo: do nothing, silently (also in --auto mode)
            return 0
        end
    end

    # Already applied for this repo + profile (the PWD hook fires on every cd)
    set -l root (git rev-parse --show-toplevel 2>/dev/null)
    if test $auto -eq 1; and test -n "$root"; and test "$__gitset_last_root" = "$root"; and test "$__gitset_last_profile" = "$profile"
        return 0
    end

    # 2. Profile values
    set -l ssh_key ""
    set -l git_name ""
    set -l git_email ""
    set -l signing_key ""

    if test "$profile" = "ArtRuntime"
        set ssh_key ~/.ssh/artruntime-github
        set git_name "ArtRuntime"
        set git_email $__gitset_email_artruntime
        set signing_key $__gitset_signingkey_artruntime
    else if test "$profile" = "alex5402"
        set ssh_key ~/.ssh/alex5402-github
        set git_name "alex5402"
        set git_email $__gitset_email_alex5402
        set signing_key $__gitset_signingkey_alex5402
    end

    if not test -f "$ssh_key"
        echo "Failed to load SSH key: $ssh_key" >&2
        if test $auto -eq 1
            # Cache the failure so cd-ing around this repo does not spam
            set -g __gitset_last_root "$root"
            set -g __gitset_last_profile "$profile"
            return 0
        end
        return 1
    end

    # Reuse an existing reachable ssh-agent to avoid spawning orphan processes
    ssh-add -l >/dev/null 2>&1
    if test $status -eq 2
        eval (ssh-agent -c) >/dev/null 2>&1
    end

    # Drop only the key a previous gitset activation loaded, not all identities
    if test -n "$__gitset_loaded_key"; and test "$__gitset_loaded_key" != "$ssh_key"
        ssh-add -d "$__gitset_loaded_key" >/dev/null 2>&1
    end

    if not ssh-add "$ssh_key" >/dev/null 2>&1
        echo "Failed to load SSH key: $ssh_key" >&2
        if test $auto -eq 1
            set -g __gitset_last_root "$root"
            set -g __gitset_last_profile "$profile"
            return 0
        end
        return 1
    end
    set -g __gitset_loaded_key "$ssh_key"

    if test -n "$root"
        git config --local user.name "$git_name"
        # Email comes from secrets.fish; never overwrite it with an empty value
        if test -n "$git_email"
            git config --local user.email "$git_email"
        end
        # Signing key ID comes from secrets.fish; never overwrite it with an empty value
        if test -n "$signing_key"
            git config --local user.signingKey "$signing_key"
        end
        git config --local commit.gpgsign true
    end

    set -g __gitset_last_root "$root"
    set -g __gitset_last_profile "$profile"

    if test $auto -eq 0
        echo "Activating Git profile: $profile"
    else if test -n "$root"
        echo "gitset: activated $profile for $root"
    end
end

# Auto-apply the profile whenever we cd into (or within) one of our repos.
# gitset --auto is a no-op outside repos / in foreign repos, and no-ops again
# once a given repo+profile has been applied, so this does not spam on cd.
function __gitset_on_pwd --on-variable PWD
    status is-interactive; or return
    gitset --auto
end

# Covers shells opened directly inside a repo (PWD hook only fires on change)
gitset --auto

function upload-go --description "Upload one or more files to gofile.io, in parallel"
    switch "$argv[1]"
        case -h --help
            printf '%s\n' \
                "Usage: upload-go [options] <file> [file ...]" \
                "" \
                "Upload one or more files to gofile.io in parallel, with a progress bar per file." \
                "" \
                "Options:" \
                "  -h, --help    Show this help and exit" \
                "" \
                "Arguments:" \
                "  <file>        File to upload. Repeatable; uploads run concurrently." \
                "" \
                "Examples:" \
                "  upload-go archive.tar.gz" \
                "  upload-go video.mp4 documents/report.pdf" \
                "  upload-go *.iso > links.txt" \
                "" \
                "Output:" \
                "  Links are printed to stdout, one per successful upload, in argument order." \
                "  Progress bars, errors and the summary are printed to stderr." \
                "  Exit status is 0 only if every file uploaded successfully." \
                "" \
                "Notes:" \
                "  Requires jq (sudo pacman -S jq)." \
                "  Each file gets its own guest download page; there is no size limit."
            return 0
    end

    if test (count $argv) -eq 0
        echo "Usage: upload-go <file> [file ...]" >&2
        return 1
    end

    if not type -q jq
        echo "error: jq is required for upload-go (install: sudo pacman -S jq)" >&2
        return 1
    end

    set -l uploaded 0
    set -l failed 0

    # Validate everything up front; only valid files are uploaded
    set -l files
    for file in $argv
        if not test -f "$file"
            echo "error: not a regular file: $file" >&2
            set failed (math $failed + 1)
            continue
        end
        set files $files "$file"
    end

    if test (count $files) -eq 0
        if test (count $argv) -gt 1
            echo "Done: $uploaded uploaded, $failed failed" >&2
        end
        return 1
    end

    # GoFile's upload endpoint routes each file to the closest region itself
    set -l url "https://upload.gofile.io/uploadfile"

    set -l tmpdir (mktemp -d)
    if test -z "$tmpdir"
        echo "error: cannot create temporary directory" >&2
        return 1
    end

    # Launch every upload at once. Each curl writes its response body to its
    # own .out file and its progress-bar output to its own .prog file.
    set -l pids
    for i in (seq (count $files))
        curl --progress-bar --connect-timeout 15 -F "file=@$files[$i]" "$url" -o $tmpdir/$i.out 2>$tmpdir/$i.prog &
        set pids $pids $last_pid
    end

    # Pacman-style progress: one bar per file, redrawn in place on stderr.
    # Only when stderr is a terminal, so piped output stays clean.
    if isatty 2
        set -l barwidth (math $COLUMNS - 45)
        if test $barwidth -lt 10
            set barwidth 10
        end
        if test $barwidth -gt 50
            set barwidth 50
        end

        set -l rendered 0
        set -l finished 0
        while true
            if test $rendered -eq 1
                printf '\033[%dA' (count $files) >&2
            end
            for i in (seq (count $files))
                set -l name (basename -- "$files[$i]")
                if test (string length $name) -gt 32
                    set name "$(string sub -l 29 -- $name)..."
                end

                # Track progress in tenths of a percent so clamping and
                # scaling stay in integer arithmetic
                set -l pct10 0
                set -l parsed (tail -c 256 $tmpdir/$i.prog 2>/dev/null | tr '\r' '\n' | command grep -oE '[0-9]+(\.[0-9]+)?%' | tail -n 1)
                if test -n "$parsed"
                    set pct10 (math --scale=0 (string replace '%' '' -- $parsed)" * 10")
                end
                if test $pct10 -gt 1000
                    set pct10 1000
                end

                set -l filled (math --scale=0 "$pct10 * $barwidth / 1000")
                set -l bar ""
                for j in (seq $barwidth)
                    if test $j -le $filled
                        set bar "$bar#"
                    else
                        set bar "$bar-"
                    end
                end
                printf '\r\033[K%s [%s] %5.1f%%\n' (string pad -r -w 32 -- "$name") $bar (math "$pct10 / 10") >&2
            end
            set rendered 1

            if test $finished -eq 1
                break
            end

            set -l alive 0
            for pid in $pids
                if kill -0 $pid 2>/dev/null
                    set alive 1
                    break
                end
            end

            if test $alive -eq 0
                # All uploads done: reap them, then render one final time
                set finished 1
                wait
            else
                sleep 0.2
            end
        end
    else
        wait
    end

    # Report results in input order: links to stdout, errors to stderr
    for i in (seq (count $files))
        set -l link (jq -r '.data.downloadPage // empty' $tmpdir/$i.out 2>/dev/null)

        if string match -rq '^https://gofile\.io/d/' -- "$link"
            echo "$link"
            set uploaded (math $uploaded + 1)
        else
            set -l resp_status (jq -r '.status // empty' $tmpdir/$i.out 2>/dev/null)
            if test -n "$resp_status"; and test "$resp_status" != ok
                echo "error: upload failed for $files[$i] (GoFile status: $resp_status)" >&2
            else
                echo "error: upload failed for $files[$i]" >&2
            end
            set failed (math $failed + 1)
        end
    end

    rm -rf $tmpdir

    if test (count $argv) -gt 1
        echo "Done: $uploaded uploaded, $failed failed" >&2
    end

    test $failed -eq 0
end


function upload-buzz --description "Upload files to BuzzHeavier via buzzuploader.py"
    # All arguments are passed straight through to buzzuploader.py, so every
    # script feature works here: --note, --anon, --json, --dry-run, --big-file,
    # --dir-name, --parent-id, --retries, --dns-servers, --no-progress, etc.
    # Run `upload-buzz -h` for the script's full help.
    if not type -q python3
        echo "error: python3 is required for upload-buzz" >&2
        return 1
    end

    # Locate buzzuploader.py ($BUZZUPLOADER_PY overrides the default paths)
    set -l script $BUZZUPLOADER_PY
    if test -z "$script"
        for candidate in ~/temp/buzzuploader/buzzuploader.py ~/.local/bin/buzzuploader.py
            if test -f "$candidate"
                set script "$candidate"
                break
            end
        end
    end
    if test -z "$script"; or not test -f "$script"
        echo "error: buzzuploader.py not found (looked in ~/temp/buzzuploader and ~/.local/bin)" >&2
        echo "       set BUZZUPLOADER_PY to its path to override" >&2
        return 1
    end

    # The token comes from $BUZZHEAVIER_TOKEN (set from secrets.fish by
    # config.fish and exported to the script). --anon, an explicit --token,
    # and -h/--help do not need it.
    set -l needs_token 1
    for arg in $argv
        switch $arg
            case -h --help --anon --token '--token=REDACTED'
                set needs_token 0
        end
    end
    if test $needs_token -eq 1
        if test -z "$BUZZHEAVIER_TOKEN"
            echo "error: BUZZHEAVIER_TOKEN is not set (see ~/.config/fish/secrets.fish)" >&2
            return 1
        end
    end

    python3 "$script" $argv
end


function upload --description "Upload one or more files to catbox.moe, in parallel"
    switch "$argv[1]"
        case -h --help
            printf '%s\n' \
                "Usage: upload [options] <file> [file ...]" \
                "" \
                "Upload one or more files to catbox.moe in parallel." \
                "" \
                "Options:" \
                "  -h, --help    Show this help and exit" \
                "" \
                "Arguments:" \
                "  <file>        File to upload. Repeatable; uploads run concurrently." \
                "" \
                "Examples:" \
                "  upload screenshot.png" \
                "  upload video.mp4 documents/report.pdf" \
                "  upload *.png > links.txt" \
                "" \
                "Output:" \
                "  Links are printed to stdout, one per successful upload, in argument order." \
                "  Progress, errors and the summary are printed to stderr." \
                "  Exit status is 0 only if every file uploaded successfully." \
                "" \
                "Notes:" \
                "  Maximum file size is 200 MB per file; for larger files use upload-go or upload-buzz." \
                "  Set CATBOX_USERHASH in ~/.config/fish/secrets.fish for account-associated uploads." \
                "  Leaving CATBOX_USERHASH empty uploads anonymously."
            return 0
    end

    if test (count $argv) -eq 0
        echo "Usage: upload <file> [file ...]" >&2
        return 1
    end

    # Optional CATBOX_USERHASH (secrets.fish): empty means anonymous upload
    set -l userhash $CATBOX_USERHASH
    set -l uploaded 0
    set -l failed 0

    # Validate everything up front; only valid files are uploaded
    set -l files
    for file in $argv
        if not test -f "$file"
            echo "error: not a regular file: $file" >&2
            set failed (math $failed + 1)
            continue
        end

        set -l size (stat -c %s -- "$file" 2>/dev/null)
        if test -z "$size"
            echo "error: cannot stat file: $file" >&2
            set failed (math $failed + 1)
            continue
        end
        if test "$size" -gt 200000000
            echo "error: $file exceeds the Catbox 200 MB limit (use upload-go or upload-buzz)" >&2
            set failed (math $failed + 1)
            continue
        end

        set files $files "$file"
    end

    if test (count $files) -eq 0
        if test (count $argv) -gt 1
            echo "Done: $uploaded uploaded, $failed failed" >&2
        end
        return 1
    end

    # Launch every upload at once; each curl writes its response to its own
    # temp file, so output cannot interleave
    set -l tmpdir (mktemp -d)
    if test -z "$tmpdir"
        echo "error: cannot create temporary directory" >&2
        return 1
    end

    for i in (seq (count $files))
        echo "Uploading $files[$i]" >&2

        set -l curl_args -4 -s -F reqtype=fileupload -F "fileToUpload=@$files[$i]"
        if test -n "$userhash"
            set curl_args $curl_args -F "userhash=$userhash"
        end

        curl $curl_args https://catbox.moe/user/api.php > $tmpdir/$i.out &
    end
    wait

    # Report results in input order: links to stdout, errors to stderr
    for i in (seq (count $files))
        set -l link (cat $tmpdir/$i.out 2>/dev/null)

        # Catbox returns a bare URL on success, plain-text error otherwise
        if string match -rq '^https://files\.catbox\.moe/' -- "$link"
            echo "$link"
            set uploaded (math $uploaded + 1)
        else if test -z "$link"
            echo "error: upload failed for $files[$i]" >&2
            set failed (math $failed + 1)
        else
            echo "error: upload failed for $files[$i]: $link" >&2
            set failed (math $failed + 1)
        end
    end

    rm -rf $tmpdir

    if test (count $argv) -gt 1
        echo "Done: $uploaded uploaded, $failed failed" >&2
    end

    test $failed -eq 0
end





function waydroid_size --description "Set Waydroid screen resolution: height and width"
    if test (count $argv) -ne 2
        echo "❌ Usage: set-waydroid-res <height> <width>"
        return 1
    end

    set height $argv[1]
    set width $argv[2]

    waydroid prop set persist.waydroid.height $height
    waydroid prop set persist.waydroid.width $width

    echo "✅ Set height: $height  width: $width"
end

function waydroid_padding --description "Set Waydroid height and width padding"
    if test (count $argv) -ne 2
        echo "❌ Usage: waydroid_padding <height_padding> <width_padding>"
        return 1
    end

    set height_padding $argv[1]
    set width_padding $argv[2]

    waydroid prop set persist.waydroid.height_padding $height_padding
    waydroid prop set persist.waydroid.width_padding $width_padding

    echo "✅ Set height padding = $height_padding and width padding = $width_padding"
end


function play-music --description "Play audio/video files from a directory, optionally shuffled"
    if test (count $argv) -eq 0
        echo "Usage: play-music [-s] <directory>"
        echo "  -s            Shuffle the playlist."
        echo "  <directory>   Directory containing the music files."
        return 1
    end

    set shuffle false
    set dir ""
    while set -q argv[1]
        switch $argv[1]
            case -s
                set shuffle true
                set argv $argv[2..-1]
            case '*'
                set dir $argv[1]
                set argv $argv[2..-1]
        end
    end

    if test -z "$dir"
        echo "❌ Error: No directory provided."
        return 1
    end

    if not test -d "$dir"
        echo "❌ Error: Directory '$dir' does not exist."
        return 1
    end

    pkill -x mpv > /dev/null 2>&1
    set -l files (find "$dir" -type f \( -iname '*.mp3' -o -iname '*.mp4' -o -iname '*.ogg' \) | sort)

    if test (count $files) -eq 0
        echo "No mp3, mp4, or ogg files found in '$dir'."
        return 1
    end

    if test "$shuffle" = true
        mpv --loop-playlist --vid=no --shuffle $files
    else
        mpv --loop-playlist --vid=no $files
    end
end

## port forward setup 😜
function port-forward
    if test (count $argv) -eq 0
        echo "❌ Please choose a port to forward."
        echo "👉 Example: port-forward 3000"
        return 1
    end

    set port $argv[1]
    echo "🌐 Forwarding localhost:$port to https://srv.us (remote port 80)..."
    ssh -R 80:localhost:$port srv.us
end


## Starship prompt
if status --is-interactive
   source ("/usr/bin/starship" init fish --print-full-init | psub)
end


## Functions
# Functions needed for !! and !$ https://github.com/oh-my-fish/plugin-bang-bang
function __history_previous_command
  switch (commandline -t)
  case "!"
    commandline -t $history[1]; commandline -f repaint
  case "*"
    commandline -i !
  end
end

function __history_previous_command_arguments
  switch (commandline -t)
  case "!"
    commandline -t ""
    commandline -f history-token-search-backward
  case "*"
    commandline -i '$'
  end
end

if [ "$fish_key_bindings" = fish_vi_key_bindings ];
  bind -Minsert ! __history_previous_command
  bind -Minsert '$' __history_previous_command_arguments
else
  bind ! __history_previous_command
  bind '$' __history_previous_command_arguments
end

# Fish command history
function history
    builtin history --show-time='%F %T '
end

function backup --argument filename
    cp $filename $filename.bak
end

# Copy DIR1 DIR2
function copy
    set count (count $argv | tr -d \n)
    if test "$count" = 2; and test -d "$argv[1]"
	set from (echo $argv[1] | string trim --right --chars=/)
	set to (echo $argv[2])
        command cp -r $from $to
    else
        command cp $argv
    end
end

# Cleanup local orphaned packages with cache
function cleanup
     sudo pacman -Sc
     paru -Sc
    while pacman -Qdtq
        sudo pacman -R (pacman -Qdtq)
    end
end


# host http using python
function open-http
    if test (count $argv) -eq 0
        echo "Usage: host-http <port>"
        return 1
    end

    set port $argv[1]
    echo "Starting HTTP server on port $port..."
    python3 -m http.server $port
end


#to play youtube with ytfzf
# alias play 'ytfzf -t' # play
# alias play-l 'ytfzf -L'
# alias play-m 'ytfzf -m --audio-only'
# alias yt-search 'ytfzf -cO'
# alias haru-play 'ytfzf -u haruna -t'



#playgif
if type -q chafa
    alias gif-play 'chafa'
end

# Replace ls with eza
alias ll 'eza --tree --level=1 --color=always --group-directories-first --icons' # preferred listing
alias lsr 'eza --color=always --git --group-directories-first --icons' # normal listing
alias lss 'eza --tree --level=2 --color=always --group-directories-first --icons' # preferred listing
alias la 'eza -a --color=always --group-directories-first --icons'  # all files and dirs
alias ls 'eza -l --color=always --group-directories-first --icons'  # long format
alias lt 'eza -aT --color=always --group-directories-first --icons' # tree listing
alias tree 'eza -aT --color=always --group-directories-first --icons' # tree listing
alias l. 'eza -ald --color=always --group-directories-first --icons .*' # show only dotfiles

# Replace some more things with better alternatives
alias catt 'bat --style header --style snip --style changes --style header'
if not test -x /usr/bin/yay; and test -x /usr/bin/paru
    alias yay 'paru'
end
alias vencord 'sh -c "$(curl -sS https://vencord.dev/install.sh)"'
## setup icat
alias icat="kitten icat"

## fix scrollback buffer clear for kitty
alias clearf "printf '\033[2J\033[3J\033[1;1H'"

alias vesktop-wayland 'vesktop --enable-features=UseOzonePlatform --ozone-platform=wayland'
alias discord-wayland 'discord --enable-features=UseOzonePlatform --ozone-platform=wayland'
alias youtube-music-wayland 'youtube-music --enable-features=UseOzonePlatform --ozone-platform=wayland'
alias github-desktop-wayland 'github-desktop --enable-features=UseOzonePlatform --ozone-platform=wayland'
alias spotify-wayland 'LD_PRELOAD=/lib/spotify-adblock.so spotify --enable-features=UseOzonePlatform --ozone-platform=wayland'

alias install 'paru -S'
alias remove 'paru -R'
alias update 'sudo pacman -Syu'

alias vimpager='nvim - -c "lua require(\"util\").colorize()"'

## distrobox containers 

alias arch-linux1 'distrobox enter arch2'

alias print-fingerprint-jar 'keytool -printcert -jarfile'
alias wayshere 'sudo mount --bind ~/Androidshere ~/.local/share/waydroid/data/media/0/Documents'
alias waystart 'waydroid show-full-ui'
alias fish-reload 'source ~/.config/fish/config.fish'
alias ipinfo 'curl ipinfo.io'
alias opencode-s 'opencode --standalone'
# git stuff

alias pull 'git pull origin $(git rev-parse --abbrev-ref HEAD)'
alias diff 'git diff'
alias push='git push origin $(git rev-parse --abbrev-ref HEAD)'

alias clone 'git clone'
alias git-push-behave 'git config --global push.default'
alias git-setefitor 'git config --global core.editor'
alias git-colour 'git config --global color.ui'
alias git-addd 'git remote add origin'

alias warpc 'warp-cli connect'
alias flex 'fastfetch'
alias warpd 'warp-cli disconnect'
alias .. 'cd ..'
alias ... 'cd ../..'
alias .... 'cd ../../..'
alias ..... 'cd ../../../..'
alias ...... 'cd ../../../../..'
if type -q expac
    alias big 'expac -H M "%m\t%n" | sort -h | nl'     # Sort installed packages according to size in MB
end
# alias dir removed: lsd is not installed (the eza ls/la/lt aliases above cover it)
alias fixpacman 'sudo rm /var/lib/pacman/db.lck'
alias gitpkg 'pacman -Q | grep -i "\-git" | wc -l' # List amount of -git packages
alias grep 'ugrep --color=auto'
alias egrep 'ugrep -E --color=auto'
alias fgrep 'ugrep -F --color=auto'
alias grub-update 'sudo grub-mkconfig -o /boot/grub/grub.cfg'
alias hw 'hwinfo --short'
alias ip 'ip -color'
alias psmem 'ps auxf | sort -nr -k 4'
alias psmem10 'ps auxf | sort -nr -k 4 | head -10'
alias rmpkg 'sudo pacman -Rdd'
alias tarnow 'tar -acf '
alias untar 'tar -zxvf '
alias vdir 'vdir --color=auto'
alias wget 'wget -c '
alias staccer 'QT_QPA_PLATFORM=xcb stacer'
alias remove-force 'sudo pacman -Rnsdd'
abbr se "sudo systemctl enable --now"
# Get fastest mirrors
alias mirror-update 'sudo reflector -f 30 -l 30 --number 10 --verbose --save /etc/pacman.d/mirrorlist'
alias mirror-age 'sudo reflector --latest 50 --number 20 --sort age --save /etc/pacman.d/mirrorlist'
alias mirror-delay 'sudo reflector --latest 50 --number 20 --sort delay --save /etc/pacman.d/mirrorlist'
alias mirrors-score 'sudo reflector --latest 50 --number 20 --sort score --save /etc/pacman.d/mirrorlist'

alias please 'sudo'
alias helpme 'echo "To print basic information about a command use tldr <command>"'
alias pacdiff 'sudo -H DIFFPROG=meld pacdiff'

# Get the error messages from journalctl
alias jctl 'journalctl -p 3 -xb'

# Recent installed packages
if type -q expac
    alias rip 'expac --timefmt="%Y-%m-%d %T" "%l\t%n %v" | sort | tail -200 | nl'
end


# fish completion for hyprkeys                             -*- shell-script -*-
# Only define/register any of this if hyprkeys is actually installed
if type -q hyprkeys

function __hyprkeys_debug
    set -l file "$BASH_COMP_DEBUG_FILE"
    if test -n "$file"
        echo "$argv" >> $file
    end
end

function __hyprkeys_perform_completion
    __hyprkeys_debug "Starting __hyprkeys_perform_completion"

    # Extract all args except the last one
    set -l args (commandline -opc)
    # Extract the last arg and escape it in case it is a space
    set -l lastArg (string escape -- (commandline -ct))

    __hyprkeys_debug "args: $args"
    __hyprkeys_debug "last arg: $lastArg"

    # Disable ActiveHelp which is not supported for fish shell
    set -l requestComp "HYPRKEYS_ACTIVE_HELP=0 $args[1] __complete $args[2..-1] $lastArg"

    __hyprkeys_debug "Calling $requestComp"
    set -l results (eval $requestComp 2> /dev/null)

    # Some programs may output extra empty lines after the directive.
    # Let's ignore them or else it will break completion.
    # Ref: https://github.com/spf13/cobra/issues/1279
    for line in $results[-1..1]
        if test (string trim -- $line) = ""
            # Found an empty line, remove it
            set results $results[1..-2]
        else
            # Found non-empty line, we have our proper output
            break
        end
    end

    set -l comps $results[1..-2]
    set -l directiveLine $results[-1]

    # For Fish, when completing a flag with an = (e.g., <program> -n=<TAB>)
    # completions must be prefixed with the flag
    set -l flagPrefix (string match -r -- '-.*=' "$lastArg")

    __hyprkeys_debug "Comps: $comps"
    __hyprkeys_debug "DirectiveLine: $directiveLine"
    __hyprkeys_debug "flagPrefix: $flagPrefix"

    for comp in $comps
        printf "%s%s\n" "$flagPrefix" "$comp"
    end

    printf "%s\n" "$directiveLine"
end

# this function limits calls to __hyprkeys_perform_completion, by caching the result behind $__hyprkeys_perform_completion_once_result
function __hyprkeys_perform_completion_once
    __hyprkeys_debug "Starting __hyprkeys_perform_completion_once"

    if test -n "$__hyprkeys_perform_completion_once_result"
        __hyprkeys_debug "Seems like a valid result already exists, skipping __hyprkeys_perform_completion"
        return 0
    end

    set --global __hyprkeys_perform_completion_once_result (__hyprkeys_perform_completion)
    if test -z "$__hyprkeys_perform_completion_once_result"
        __hyprkeys_debug "No completions, probably due to a failure"
        return 1
    end

    __hyprkeys_debug "Performed completions and set __hyprkeys_perform_completion_once_result"
    return 0
end

# this function is used to clear the $__hyprkeys_perform_completion_once_result variable after completions are run
function __hyprkeys_clear_perform_completion_once_result
    __hyprkeys_debug ""
    __hyprkeys_debug "========= clearing previously set __hyprkeys_perform_completion_once_result variable =========="
    set --erase __hyprkeys_perform_completion_once_result
    __hyprkeys_debug "Succesfully erased the variable __hyprkeys_perform_completion_once_result"
end

function __hyprkeys_requires_order_preservation
    __hyprkeys_debug ""
    __hyprkeys_debug "========= checking if order preservation is required =========="

    __hyprkeys_perform_completion_once
    if test -z "$__hyprkeys_perform_completion_once_result"
        __hyprkeys_debug "Error determining if order preservation is required"
        return 1
    end

    set -l directive (string sub --start 2 $__hyprkeys_perform_completion_once_result[-1])
    __hyprkeys_debug "Directive is: $directive"

    set -l shellCompDirectiveKeepOrder 32
    set -l keeporder (math (math --scale 0 $directive / $shellCompDirectiveKeepOrder) % 2)
    __hyprkeys_debug "Keeporder is: $keeporder"

    if test $keeporder -ne 0
        __hyprkeys_debug "This does require order preservation"
        return 0
    end

    __hyprkeys_debug "This doesn't require order preservation"
    return 1
end



function __hyprkeys_prepare_completions
    __hyprkeys_debug ""
    __hyprkeys_debug "========= starting completion logic =========="

    # Start fresh
    set --erase __hyprkeys_comp_results

    __hyprkeys_perform_completion_once
    __hyprkeys_debug "Completion results: $__hyprkeys_perform_completion_once_result"

    if test -z "$__hyprkeys_perform_completion_once_result"
        __hyprkeys_debug "No completion, probably due to a failure"
        # Might as well do file completion, in case it helps
        return 1
    end

    set -l directive (string sub --start 2 $__hyprkeys_perform_completion_once_result[-1])
    set --global __hyprkeys_comp_results $__hyprkeys_perform_completion_once_result[1..-2]

    __hyprkeys_debug "Completions are: $__hyprkeys_comp_results"
    __hyprkeys_debug "Directive is: $directive"

    set -l shellCompDirectiveError 1
    set -l shellCompDirectiveNoSpace 2
    set -l shellCompDirectiveNoFileComp 4
    set -l shellCompDirectiveFilterFileExt 8
    set -l shellCompDirectiveFilterDirs 16

    if test -z "$directive"
        set directive 0
    end

    set -l compErr (math (math --scale 0 $directive / $shellCompDirectiveError) % 2)
    if test $compErr -eq 1
        __hyprkeys_debug "Received error directive: aborting."
        # Might as well do file completion, in case it helps
        return 1
    end

    set -l filefilter (math (math --scale 0 $directive / $shellCompDirectiveFilterFileExt) % 2)
    set -l dirfilter (math (math --scale 0 $directive / $shellCompDirectiveFilterDirs) % 2)
    if test $filefilter -eq 1; or test $dirfilter -eq 1
        __hyprkeys_debug "File extension filtering or directory filtering not supported"
        # Do full file completion instead
        return 1
    end

    set -l nospace (math (math --scale 0 $directive / $shellCompDirectiveNoSpace) % 2)
    set -l nofiles (math (math --scale 0 $directive / $shellCompDirectiveNoFileComp) % 2)

    __hyprkeys_debug "nospace: $nospace, nofiles: $nofiles"

    if test $nospace -ne 0; or test $nofiles -eq 0
        set -l prefix (commandline -t | string escape --style=regex)
        __hyprkeys_debug "prefix: $prefix"

        set -l completions (string match -r -- "^$prefix.*" $__hyprkeys_comp_results)
        set --global __hyprkeys_comp_results $completions
        __hyprkeys_debug "Filtered completions are: $__hyprkeys_comp_results"

        # Important not to quote the variable for count to work
        set -l numComps (count $__hyprkeys_comp_results)
        __hyprkeys_debug "numComps: $numComps"

        if test $numComps -eq 1; and test $nospace -ne 0
            # We must first split on \t to get rid of the descriptions to be
            # able to check what the actual completion will be.
            # We don't need descriptions anyway since there is only a single
            # real completion which the shell will expand immediately.
            set -l split (string split --max 1 \t $__hyprkeys_comp_results[1])

            # Fish won't add a space if the completion ends with any
            # of the following characters: @=/:.,
            set -l lastChar (string sub -s -1 -- $split)
            if not string match -r -q "[@=/:.,]" -- "$lastChar"
                __hyprkeys_debug "Adding second completion to perform nospace directive"
                set --global __hyprkeys_comp_results $split[1] $split[1].
                __hyprkeys_debug "Completions are now: $__hyprkeys_comp_results"
            end
        end

        if test $numComps -eq 0; and test $nofiles -eq 0
            __hyprkeys_debug "Requesting file completion"
            return 1
        end
    end

    return 0
end


if type -q "hyprkeys"
   complete --do-complete "hyprkeys " > /dev/null 2>&1
end

# Remove any pre-existing completions for the program since we will be handling all of them.
complete -c hyprkeys -e
complete -c hyprkeys -n '__hyprkeys_clear_perform_completion_once_result'
complete -c hyprkeys -n 'not __hyprkeys_requires_order_preservation && __hyprkeys_prepare_completions' -f -a '$__hyprkeys_comp_results'
complete -k -c hyprkeys -n '__hyprkeys_requires_order_preservation && __hyprkeys_prepare_completions' -f -a '$__hyprkeys_comp_results'

end # hyprkeys installed

set -g fzf_preview_dir_cmd 'eza --all --color=always'
set -g fzf_fd_opts --hidden --max-depth 5
# The fzf.fish plugin pipes git previews through $fzf_diff_highlighter, so only
# set it when a highlighter is actually installed (neither was, previously).
if type -q delta
    set -g fzf_diff_highlighter 'delta --paging=never --width=20'
else if type -q diff-so-fancy
    set -g fzf_diff_highlighter 'diff-so-fancy'
else
    set -e fzf_diff_highlighter
end

export FZF_DEFAULT_COMMAND="fd --hidden --strip-cwd-prefix --exclude .gradle"
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
export FZF_ALT_C_COMMAND="fd --type=d --hidden --strip-cwd-prefix --exclude .git"
export FZF_ALT_C_OPTS="--preview 'eza --tree --color=always {} | head -200'"
# fzf runs previews through $SHELL (fish, incl. via _fzf_wrapper), so the plugin
# helper works here. The old $show_file_or_dir_preview is a bash/zsh fzf-snippet
# variable that was never defined in fish, so the preview expanded to empty.
export FZF_CTRL_T_OPTS="--preview '_fzf_preview_file {}'"


# Claude Code custom API integration
set -gx ANTHROPIC_BASE_URL "http://127.0.0.1:18080"
# Secrets (API keys/tokens/gitset emails/signing keys) live in secrets.fish (chmod 600, do
# not commit), sourced near the top of this file. ~/.local/bin is already
# added to PATH (guarded) above.
