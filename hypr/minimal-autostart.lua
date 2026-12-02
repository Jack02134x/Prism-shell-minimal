-- Loaded by install.sh from the user's Hyprland configuration.
hl.on("hyprland.start", function()
    hl.exec_cmd([[pgrep -u "$(id -u)" -x awww-daemon >/dev/null || awww-daemon]])
    hl.exec_cmd("sleep 1; awww restore")
    hl.exec_cmd("qs --no-duplicate")
    hl.exec_cmd([[pgrep -u "$(id -u)" -f '[w]l-paste --watch cliphist store' >/dev/null ||
                  pgrep -u "$(id -u)" -f '[w]l-paste --type text --watch cliphist store' >/dev/null ||
                  wl-paste --type text --watch cliphist store]])
    hl.exec_cmd([[pgrep -u "$(id -u)" -f '[w]l-paste --watch cliphist store' >/dev/null ||
                  pgrep -u "$(id -u)" -f '[w]l-paste --type image --watch cliphist store' >/dev/null ||
                  wl-paste --type image --watch cliphist store]])
end)
