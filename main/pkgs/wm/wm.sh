usage() {
  cat >&2 <<'USAGE'
usage: wm outputs                    JSON: [{name, focused, scale, mode, modes, current}]
       wm focused-output             name of the focused output
       wm set-mode OUTPUT WxH[@R]    e.g. wm set-mode HDMI-A-1 1920x1080@240
       wm set-scale OUTPUT SCALE
       wm quit                       end the compositor session (log out)
       wm launch COMMAND             run COMMAND (sh -c); its window opens on the
                                     workspace focused now, even if focus moves
                                     on while it starts

Modes are {width, height, refresh} with refresh in Hz; current indexes modes.
USAGE
  exit 2
}

backend() {
  if [[ -S "${NIRI_SOCKET:-}" ]]; then
    echo niri
  elif [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    echo hyprland
  else
    echo "wm: neither niri nor Hyprland is running" >&2
    return 1
  fi
}

outputs() {
  local wm
  wm=$(backend)

  case $wm in
  niri)
    local focused
    focused=$(niri msg --json focused-output | jq -r '.name')
    niri msg --json outputs | jq --arg focused "$focused" '
      [.[] | select(.current_mode != null)
       | (.modes | map({width, height, refresh: (.refresh_rate / 1000)})) as $modes
       | {name, focused: (.name == $focused), scale: .logical.scale,
          mode: $modes[.current_mode], modes: $modes, current: .current_mode}]'
    ;;
  hyprland)
    # availableModes are "WxH@R.RRHz" strings; current is the closest one
    hyprctl -j monitors | jq '
      [.[] | . as $m
       | [.availableModes[]
          | capture("(?<w>[0-9]+)x(?<h>[0-9]+)@(?<r>[0-9.]+)Hz")
          | {width: (.w | tonumber), height: (.h | tonumber), refresh: (.r | tonumber)}] as $modes
       | {name, focused, scale,
          mode: {width, height, refresh: .refreshRate}, modes: $modes,
          current: ($modes | to_entries
            | map(select(.value.width == $m.width and .value.height == $m.height))
            | min_by((.value.refresh - $m.refreshRate) | fabs) | .key)}]'
    ;;
  esac
}

# Values end up in Lua source on Hyprland, so only accept plain tokens
check() {
  [[ $2 =~ $3 ]] || {
    echo "wm: invalid $1: $2" >&2
    exit 2
  }
}

hypr_eval() {
  local result
  result=$(hyprctl eval "$1")
  [[ $result == ok ]] || {
    echo "wm: hyprctl eval: $result" >&2
    return 1
  }
}

set_mode() {
  check output "$1" '^[A-Za-z0-9-]+$'
  check mode "$2" '^[0-9]+x[0-9]+(@[0-9.]+)?$'

  local wm
  wm=$(backend)
  case $wm in
  niri) niri msg output "$1" mode "$2" ;;
  # Runtime monitor rule; merges into the configured one for this output
  hyprland) hypr_eval "hl.monitor({ output = \"$1\", mode = \"$2\" })" ;;
  esac
}

set_scale() {
  check output "$1" '^[A-Za-z0-9-]+$'
  check scale "$2" '^[0-9]+(\.[0-9]+)?$'

  local wm
  wm=$(backend)
  case $wm in
  niri) niri msg output "$1" scale "$2" ;;
  hyprland) hypr_eval "hl.monitor({ output = \"$1\", scale = $2 })" ;;
  esac
}

quit() {
  local wm
  wm=$(backend)
  case $wm in
  niri) niri msg action quit --skip-confirmation ;;
  # Compositor exits mid-request, so no "ok" reply to check
  hyprland) hyprctl eval "hl.dispatch(hl.dsp.exit())" >/dev/null || true ;;
  esac
}

# Is process $1 process $2 or one of its descendants?
descends() {
  local pid=$1 root=$2 stat
  while ((pid > 1)); do
    ((pid == root)) && return 0
    # read, not $(<file): a missing file there exits the script under set -e
    { read -r stat <"/proc/$pid/stat"; } 2>/dev/null || return 1
    # Fields after the command name, which can hold spaces: state ppid ...
    stat=${stat##*) }
    read -r _ pid _ <<<"$stat"
  done
  return 1
}

# Running or not yet reaped? A zombie means it has exited
alive() {
  local stat
  { read -r stat <"/proc/$1/stat"; } 2>/dev/null || return 1
  stat=${stat##*) }
  [[ ${stat%% *} != Z ]]
}

niri_request() {
  printf '%s\n' "$1" | socat - "UNIX-CONNECT:$NIRI_SOCKET" >/dev/null
}

# niri has no "open this launch on workspace N" (Hyprland exec rules do), so
# watch for the launched program's first new window and move it back to the
# workspace focused at launch, without moving focus. The window is matched by
# process: the launched shell or a descendant of it. A program that hands off
# to another process and exits (xdg-open, D-Bus activation, an already open
# browser) is followed only briefly: the first new window within HANDOFF_SECS
# of the shell exiting
follow_niri() {
  local ws=$1 cmd=$2
  local -r WAIT_SECS=60 HANDOFF_SECS=10

  coproc EVENTS { exec niri msg --json event-stream; }
  # Own copy: bash drops EVENTS once the stream process exits
  local events stream=$EVENTS_PID
  exec {events}<&"${EVENTS[0]}"

  local line known=
  # The stream opens with the current state: windows already open aren't ours
  while IFS= read -r -t 5 line <&"$events"; do
    known=$(jq -c 'select(.WindowsChanged) | [.WindowsChanged.windows[].id]' <<<"$line")
    [[ -n $known ]] && break
  done

  setsid sh -c "$cmd" </dev/null >/dev/null 2>&1 &
  local root=$! deadline=$((SECONDS + WAIT_SECS)) handoff=0 status
  local id pid on
  # No state read: launch only
  [[ -n $known ]] || deadline=0

  while ((SECONDS < deadline)); do
    if ((!handoff)) && ! alive "$root"; then
      handoff=1
      ((SECONDS + HANDOFF_SECS < deadline)) && deadline=$((SECONDS + HANDOFF_SECS))
    fi
    status=0
    IFS= read -r -t 1 line <&"$events" || status=$?
    # Over 128: timed out, check again. Otherwise the stream ended
    ((status > 128)) && continue
    ((status == 0)) || break
    read -r id pid on < <(jq -r --argjson known "$known" '
      .WindowOpenedOrChanged.window // empty
      | select(.id as $id | $known | index($id) | not)
      | "\(.id) \(.pid // 0) \(.workspace_id // 0)"' <<<"$line") || continue
    descends "$pid" "$root" || ((handoff)) || continue

    if [[ $on != "$ws" ]]; then
      niri_request "$(jq -nc --argjson w "$id" --argjson ws "$ws" \
        '{Action: {MoveWindowToWorkspace: {window_id: $w, reference: {Id: $ws}, focus: false}}}')"
    fi
    break
  done
  kill "$stream" 2>/dev/null || true
}

launch() {
  local cmd=$1
  # Nothing picked (a menu closed with Escape)
  [[ -n ${cmd//[[:space:]]/} ]] || return 0

  local wm ws
  wm=$(backend)
  case $wm in
  niri)
    ws=$(niri msg --json workspaces | jq -er '.[] | select(.is_focused) | .id')
    # Detached: callers (key binds, menus) shouldn't wait on the watch
    setsid -f "${BASH_SOURCE[0]}" _follow-niri "$ws" "$cmd" </dev/null >/dev/null 2>&1
    ;;
  hyprland)
    # Exec rules track the launched process; silent stays off a
    # workspace left in the meantime. It also skips focusing the window, so the
    # tag has hyprland.lua do that if its workspace is still the active one.
    # The command goes in a Lua long string with a level it doesn't contain
    ws=$(hyprctl -j activeworkspace | jq -er '.id')
    local eq=
    while [[ $cmd == *"]$eq]"* ]]; do eq+="="; done
    hypr_eval "hl.dispatch(hl.dsp.exec_cmd([${eq}[$cmd]${eq}], { workspace = \"$ws silent\", tag = \"+launched\" }))"
    ;;
  esac
}

case ${1:-} in
outputs) outputs ;;
launch)
  [[ $# -eq 2 ]] || usage
  launch "$2"
  ;;
_follow-niri) follow_niri "$2" "$3" ;;
quit) quit ;;
focused-output) outputs | jq -er '.[] | select(.focused) | .name' ;;
set-mode)
  [[ $# -eq 3 ]] || usage
  set_mode "$2" "$3"
  ;;
set-scale)
  [[ $# -eq 3 ]] || usage
  set_scale "$2" "$3"
  ;;
*) usage ;;
esac
