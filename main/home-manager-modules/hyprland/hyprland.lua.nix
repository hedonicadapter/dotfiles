{
  outputs,
  lib,
  inputs,
  pkgs,
  # home-manager-modules/compositor
  session,
  # Store path of the CRT shader, or null
  screenShader ? null,
  ...
}: let
  inherit (lib) boolToString concatMapStringsSep concatStringsSep mapAttrsToList optional optionalString;
  processColor = color: lib.toLower (builtins.substring 1 6 (builtins.toString color));

  hyprsplitSrc = inputs.hyprsplit.packages.${pkgs.system}.hyprsplitlua;

  # JSON strings and numbers are valid Lua literals
  lua = builtins.toJSON;
  # Shared regexes search like niri's; Hyprland's RE2 engine full-matches
  fullMatch = re: ".*(?:${re}).*";

  monitor = name: o: let
    mode =
      if o.mode == null
      then "preferred"
      else o.mode;
    position =
      if o.position == null
      then "auto"
      else "${toString o.position.x}x${toString o.position.y}";
  in "hl.monitor({ output = ${lua name}, mode = ${lua mode}, position = ${lua position}, scale = ${lua o.scale}${optionalString o.vrr ", vrr = 1"} })";

  # Hyprland speed is in tenths of a second; curve named after its role
  animation = leaf: role: extra: let
    a = session.animations.${role};
    points = c: "{ {${lua (builtins.elemAt c 0)}, ${lua (builtins.elemAt c 1)}}, {${lua (builtins.elemAt c 2)}, ${lua (builtins.elemAt c 3)}} }";
  in
    optionalString (a != null) (concatStringsSep "\n" [
      "hl.curve(${lua role}, { type = \"bezier\", points = ${points a.curve} })"
      "hl.animation({ leaf = ${lua leaf}, enabled = true, speed = ${lua (a.ms / 100.0)}, bezier = ${lua role}${optionalString (extra ? style) ", style = ${lua extra.style}"} })"
    ]);

  # Monitor-local expressions for niri's relative-to corners
  move = {
    x,
    y,
    relativeTo,
  }: let
    fromRight = "monitor_w-window_w-${toString x}";
    fromBottom = "monitor_h-window_h-${toString y}";
    corners = {
      "top-left" = [(toString x) (toString y)];
      "top-right" = [fromRight (toString y)];
      "bottom-left" = [(toString x) fromBottom];
      "bottom-right" = [fromRight fromBottom];
    };
    xy = corners.${relativeTo} or (throw "hyprland: unsupported relative-to ${relativeTo}");
  in "{ ${lua (builtins.elemAt xy 0)}, ${lua (builtins.elemAt xy 1)} }";

  windowRule = r: let
    m = r.match;
    class =
      if m.appId != null && r.exclude.appId != null
      then throw "hyprland: a rule can't both match and exclude app-ids"
      else if m.appId != null
      then fullMatch m.appId
      else if r.exclude.appId != null
      then "negative:${fullMatch r.exclude.appId}"
      else null;
    # Focus-dependent opacity is Hyprland's "active inactive" pair
    opacity =
      if m.active == false
      then "1.0 ${lua r.opacity}"
      else if m.active == true
      then "${lua r.opacity} 1.0"
      else lua r.opacity;
    matches =
      optional (class != null) "class = ${lua class}"
      ++ optional (m.title != null) "title = ${lua (fullMatch m.title)}"
      ++ optional (m.active != null && r.opacity == null) "focus = ${boolToString m.active}";
    effects =
      optional (r.float != null) "float = ${boolToString r.float}"
      ++ optional (r.focus == false) "no_initial_focus = true"
      ++ optional (r.center != null) "center = ${boolToString r.center}"
      ++ optional (r.stayFocused != null) "stay_focused = ${boolToString r.stayFocused}"
      ++ optional (r.position != null) "move = ${move r.position}"
      ++ optional (r.opacity != null) "opacity = ${lua opacity}";
  in
    if m.atStartup != null
    then throw "hyprland: no at-startup match; mark the rule only = \"niri\""
    else "hl.window_rule({ match = { ${concatStringsSep ", " matches} }, ${concatStringsSep ", " effects} })";
  windowRules = builtins.filter (r: r.only != "niri") session.windowRules;

  mods = {
    Mod = "SUPER";
    Shift = "SHIFT";
    Ctrl = "CTRL";
    Alt = "ALT";
  };
  workspaceAction = {
    focusWindowOrWorkspaceRight = ''focus_window_or_workspace("r")'';
    focusWindowOrWorkspaceLeft = ''focus_window_or_workspace("l")'';
    moveWindowOrToWorkspaceRight = ''move_window_or_to_workspace("r")'';
    moveWindowOrToWorkspaceLeft = ''move_window_or_to_workspace("l")'';
  };
  workspaceBind = b: let
    keys = concatStringsSep " + " (map (mod: mods.${mod}) b.mods ++ [b.key]);
  in "hl.bind(${lua keys}, ${workspaceAction.${b.action}}, { description = ${lua b.desc} })";
  launcherBind = b: let
    keys = concatStringsSep " + " (map (mod: mods.${mod}) b.mods ++ [b.key]);
  in "hl.bind(${lua keys}, hl.dsp.exec_cmd(${lua b.cmd}), { description = ${lua b.desc}${optionalString b.locked ", locked = true"} })";
in ''
  local mainMod = "SUPER"

  local terminal    = "kitty"
  -- local editor   = "neovide"
  local fileManager = "nautilus"
  local menu        = "tofi-run"
  local mail        = "xdg-open https://mail.google.com"
  local browser     = "zen-beta"
  local music       = "spotify"

  -- autostart
  hl.on("hyprland.start", function()
    hl.exec_cmd("bash ~/.config/hypr/auto-float-unfloat.sh")

    hl.dispatch(hl.dsp.exec_cmd(terminal .. " --detach --hold -e nvim ~/big-todo.md", { workspace = "1 silent" }))
    hl.dispatch(hl.dsp.exec_cmd(browser, { workspace = "1 silent" }))
    hl.dispatch(hl.dsp.exec_cmd("obsidian", { workspace = "5 silent" }))
  end)

  -- `wm launch` opens windows with "silent", which keeps Hyprland off their
  -- workspace but also never focuses them. Focus them when still looking at it
  hl.on("window.open", function(w)
    local launched = false
    for _, tag in ipairs(w.tags) do
      -- Tags set by rules get a trailing *
      if tag == "launched*" then launched = true end
    end
    local active = hl.get_active_workspace()
    if launched and active and w.workspace and w.workspace.id == active.id then
      hl.dispatch(hl.dsp.focus({ window = w }))
    end
  end)

  hl.on("window.close", function()
    hl.exec_cmd(${lua session.sounds.windowClose})
  end)

  -- env (set before display server init)
  -- hl.env("AQ_DRM_DEVICES", "/dev/dri/card0:/dev/dri/card1")

  hl.env("XCURSOR_SIZE", "100")
  hl.env("XCURSOR_THEME", "rah")
  hl.env("HYPRCURSOR_THEME", "rah")
  hl.env("HYPRCURSOR_SIZE", "100")

  hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
  hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
  hl.env("GSK_RENDERER", "ngl") -- error 71 gtk

  ${concatStringsSep "\n" (mapAttrsToList monitor session.outputs)}

  -- for AlfredoSequeida/hints
  -- hl.device({
  --  name = "ydotoold-virtual-device-1",
  --  accel_profile = "flat",
  -- })

  hl.config({
    xwayland = {
      force_zero_scaling = true,
      use_nearest_neighbor = false,
    },

    input = {
      kb_layout = "se",

      accel_profile = "adaptive",
      -- accel_profile = "custom 4 0.3 0.4 0.75 0.9 0.95 1.0",
      -- sensitivity = 1.0,

      follow_mouse = 1,

      repeat_rate = 20,
      repeat_delay = 200,

      touchpad = {
        natural_scroll = true,
      },
    },

    general = {
      gaps_in = 8,
      -- Sides and bottom also clear the AGS frame; the bar reserves the top
      gaps_out = {
        top = ${toString session.barSpacing},
        right = ${toString (session.windowGap + session.screenGap)},
        bottom = ${toString (session.windowGap + session.screenGap)},
        left = ${toString (session.windowGap + session.screenGap)},
      },
      border_size = ${toString session.borderWidth},
      ["col.active_border"] = "rgb(${processColor outputs.palette.base04})",
      ["col.inactive_border"] = "rgb(${processColor outputs.palette.base03})",

      layout = "dwindle",

      allow_tearing = false,
      no_focus_fallback = true,
    },

    debug = {
      damage_tracking = 0,
      vfr = true, -- was misc.vfr
    },

    decoration = {
      dim_inactive = true,
      dim_strength = 0.3,

      rounding = 0,
${optionalString (screenShader != null) ''

      -- colour and dimming come from sunsetr, see anti-sleep-neglector
      screen_shader = ${lua "${screenShader}"},
''}
      blur = { enabled = false },
      shadow = { enabled = false },
    },

    animations = {
      enabled = true,
    },

    dwindle = {
      preserve_split = true,
    },

    -- gestures.workspace_swipe removed upstream; it was off

    misc = {
      force_default_wallpaper = -1,
      disable_hyprland_logo = true,
      disable_splash_rendering = true,
      focus_on_activate = false,
      animate_manual_resizes = true,
      on_focus_under_fullscreen = 2, -- was new_window_takes_over_fullscreen=2; verify feel
      initial_workspace_tracking = 0,
      -- vrr = 2,
    },

    cursor = {
      -- Draw the cursor into each frame. On its own hardware plane it kept
      -- vanishing until the mouse moved
      no_hardware_cursors = 1,
    },

    opengl = {
      nvidia_anti_flicker = false,
    },

    render = {
      direct_scanout = 2,
    },

    binds = {
      workspace_center_on = 1,
    },
  })

  -- Timing from compositor/animations.nix
  ${animation "layers" "fade" {}}
  ${animation "fade" "fade" {}}
  ${animation "windows" "windowOpen" {style = "popin";}}
  ${animation "windowsOut" "windowClose" {style = "slide";}}
  ${animation "workspaces" "workspaceSwitch" {style = "slide";}}

  hl.curve("easeOutBack", { type = "bezier", points = { {0.34, 1.56}, {0.64, 1} } })
  -- hl.animation({ leaf = "border",      enabled = true, speed = 3.5,  bezier = "fade" })
  -- hl.animation({ leaf = "borderangle", enabled = true, speed = 11.5, bezier = "easeOutBack" })

  -- Maximized windows fill everything below the bar, like niri's
  -- maximize-window-to-edges; the AGS bar and frame move out to the edge
  hl.workspace_rule({ workspace = "f[1]", gaps_out = 0, no_border = true })

  hl.workspace_rule({ workspace = "1",  default_name = "main" })
  hl.workspace_rule({ workspace = "2",  default_name = "misc" })
  hl.workspace_rule({ workspace = "3",  default_name = "misc" })
  hl.workspace_rule({ workspace = "4",  default_name = "misc" })
  hl.workspace_rule({ workspace = "5",  default_name = "misc" })
  hl.workspace_rule({ workspace = "6",  default_name = "misc" })
  hl.workspace_rule({ workspace = "7",  default_name = "misc" })
  hl.workspace_rule({ workspace = "8",  default_name = "misc" })
  hl.workspace_rule({ workspace = "9",  default_name = "misc" })
  hl.workspace_rule({ workspace = "10", default_name = "misc" })

  hl.window_rule({ match = { float = false, workspace = "w[tv1]" }, border_size = 0 })
  hl.window_rule({ match = { float = false, workspace = "w[tv1]" }, rounding = 0 })
  hl.window_rule({ match = { float = false, workspace = "f[1]" },   border_size = 0 })
  hl.window_rule({ match = { float = false, workspace = "f[1]" },   rounding = 0 })

  ${concatMapStringsSep "\n" windowRule windowRules}

  package.path = package.path .. ";${hyprsplitSrc}/share/?/init.lua"
  local hs = require("hyprsplit")
  hs.config({
    num_workspaces = 4,
    persistent_workspaces = true,
  })

  ${concatMapStringsSep "\n" launcherBind session.launcherBinds}
  -- hl.bind("SUPER + Y", hl.dsp.exec_cmd("hints --mode scroll"))

  hl.bind(mainMod .. " + W", hl.dsp.window.close(), { description = "Close window" })
  hl.bind(mainMod .. " + SHIFT + F", hl.dsp.window.float(), { description = "Toggle floating" })
  hl.bind(mainMod .. " + M", hl.dsp.window.fullscreen({ mode = "maximized" }), { description = "Maximize" })
  hl.bind(mainMod .. " + SHIFT + M", hl.dsp.window.fullscreen({ mode = "fullscreen" }), { description = "Fullscreen" })

  -- Focus in direction; flash that screen edge if focused window didn't change
  local edge_side = { l = "left", r = "right", u = "top", d = "bottom" }
  local function focus_or_flash(direction)
    local function focused()
      local w = hl.get_active_window()
      return w and w.address
    end
    return function()
      local before = focused()
      hl.dispatch(hl.dsp.focus({ direction = direction }))
      if focused() == before then
        hl.exec_cmd(${lua session.edgeHitCmd} .. " " .. edge_side[direction])
      end
    end
  end

  hl.bind(mainMod .. " + K", focus_or_flash("u"), { description = "Focus up" })
  hl.bind(mainMod .. " + J", focus_or_flash("d"), { description = "Focus down" })
  -- H/L: windows and workspaces, rendered from compositor/workspace-binds.nix below

  hl.bind(mainMod .. " + up", hl.dsp.window.cycle_next(), { description = "Cycle windows" })

  hl.bind(mainMod .. " + SHIFT + K", hl.dsp.window.move({ direction = "u" }), { description = "Move up" })
  hl.bind(mainMod .. " + SHIFT + J", hl.dsp.window.move({ direction = "d" }), { description = "Move down" })

  hl.bind(mainMod .. " + CTRL + H", hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true, description = "Narrower" })
  hl.bind(mainMod .. " + CTRL + L", hl.dsp.window.resize({ x = 30, y = 0, relative = true }), { repeating = true, description = "Wider" })
  hl.bind(mainMod .. " + CTRL + K", hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true, description = "Shorter" })
  hl.bind(mainMod .. " + CTRL + J", hl.dsp.window.resize({ x = 0, y = 30, relative = true }), { repeating = true, description = "Taller" })

  -- switch to Nth workspace on focused monitor
  for i = 1, 4 do
    hl.bind(mainMod .. " + " .. i, hs.dsp.focus({ workspace = i }), { description = "Focus workspace " .. i })
  end
  -- move active window to Nth workspace (follows focus); SHIFT+0 -> 10
  for i = 1, 10 do
    local key = (i == 10) and "0" or tostring(i)
    hl.bind(mainMod .. " + SHIFT + " .. key, hs.dsp.window.move({ workspace = i, follow = true }), { description = "Move to workspace " .. i })
  end

  -- L/H: window right/left, else the next/previous workspace on this monitor
  -- (hyprsplit, no wrapping), landing on its last focused window. Flash the
  -- edge when there's neither. hs.dsp.* return functions: call them directly
  local function workspace_step(dir) return dir == "r" and "+1" or "-1" end
  local function focus_window_or_workspace(dir)
    local function focused()
      local w = hl.get_active_window()
      return w and w.address
    end
    return function()
      local before = focused()
      hl.dispatch(hl.dsp.focus({ direction = dir }))
      if focused() ~= before then return end
      hs.dsp.focus({ workspace = workspace_step(dir) })()
      -- Both workspaces empty reads as unchanged too, so only flash from a window
      if before and focused() == before then
        hl.exec_cmd(${lua session.edgeHitCmd} .. " " .. edge_side[dir])
      end
    end
  end

  -- Shift+L/H: move the window right/left when something is there to move past
  -- (probed by focusing that way and back), else to the next/previous workspace
  local function move_window_or_to_workspace(dir)
    return function()
      local w = hl.get_active_window()
      if not w then return end
      hl.dispatch(hl.dsp.focus({ direction = dir }))
      local neighbour = hl.get_active_window()
      if neighbour and neighbour.address ~= w.address then
        hl.dispatch(hl.dsp.focus({ window = w }))
        hl.dispatch(hl.dsp.window.move({ direction = dir }))
      else
        hs.dsp.window.move({ workspace = workspace_step(dir), follow = true })()
      end
    end
  end

  ${concatMapStringsSep "\n" workspaceBind (builtins.filter (b: b.only != "niri") session.workspaceBinds)}

  -- move/resize with mainMod + LMB/RMB drag
  hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
  hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
''
