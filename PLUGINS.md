# DMS plugins

Third-party plugins are restored from the lockfile (no vendored source):

```bash
dms plugins restore   # installs exact revisions from .config/dms/plugins.lock.json
```

- **calculator** — `https://github.com/rochacbruno/DankCalculator` @ `de63b2a40b82`

Local plugin included in this repo:

- **hydeFx** — `.config/dms/plugins/hydeFx/` (screen shader + animation
  preset settings page for DMS; shells out to `~/.config/hypr/shader.sh`
  and `animation.sh`)

Hyprland plugin (built from source, not vendored): see
`dependency.txt` (Plugins section) and `scripts/build-scrolloverview.sh`.
