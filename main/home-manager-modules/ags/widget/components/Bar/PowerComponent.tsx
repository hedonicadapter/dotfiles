import Gtk from "gi://Gtk?version=3.0";
import { createPoll } from "ags/time";

// Desktop's draw at the wall, from its GRILLPLATS plug via Home Assistant.
// Entity id follows from naming the plug "Desktop" there
const URL = "http://127.0.0.1:8123/api/states/sensor.desktop_power";
// Long-lived access token, by hand: must not end up in the repo or nix store
const TOKEN_FILE = "$HOME/.config/home-assistant/token";

// Low-power mode (nix-modules/idle-low-power.nix); the unit is active while it's on
const IDLE_UNIT = "idle-low-power.service";

type Power = { watts: number | null; idle: boolean };

// Null without token, plug or Home Assistant
function parseWatts(out: string): number | null {
  try {
    const { state, attributes } = JSON.parse(out);
    const value = parseFloat(state);
    if (!Number.isFinite(value)) return null;
    return attributes?.unit_of_measurement === "kW" ? value * 1000 : value;
  } catch {
    return null;
  }
}

// First line: state of the idle unit. Rest: Home Assistant's JSON, if any
function parsePower(out: string): Power {
  const [unit, ...json] = out.split("\n");
  return { watts: parseWatts(json.join("\n")), idle: unit.trim() === "active" };
}

function text({ watts, idle }: Power): string {
  return [watts === null ? "" : `${Math.round(watts)}W`, idle ? "IDLE" : ""]
    .filter(Boolean)
    .join(" ");
}

const power = createPoll<Power>(
  { watts: null, idle: false },
  10000,
  [
    "bash",
    "-c",
    // Header through stdin, so the token isn't visible in the process list
    `systemctl is-active ${IDLE_UNIT} || true
     [ -r "${TOKEN_FILE}" ] || exit 0
     printf 'Authorization: Bearer %s' "$(< "${TOKEN_FILE}")" |
       curl -sf -m 5 -H @- ${URL} || true`,
  ],
  parsePower,
);

export default function PowerComponent() {
  return (
    <box
      class="bar-item power"
      visible={power.as((p) => text(p) !== "")}
      tooltipText={power.as((p) =>
        p.idle ? "Desktop power draw, CPU in low-power mode" : "Desktop power draw",
      )}
    >
      <box
        class="main"
        halign={Gtk.Align.START}
        valign={Gtk.Align.CENTER}
      >
        <icon
          class="spaced-icon"
          icon="power-pixel-symbolic"
          valign={Gtk.Align.CENTER}
        />
        <label
          valign={Gtk.Align.CENTER}
          label={power.as(text)}
        />
      </box>
    </box>
  );
}
