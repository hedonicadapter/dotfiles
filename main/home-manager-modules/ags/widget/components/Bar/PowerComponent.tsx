import Gtk from "gi://Gtk?version=3.0";
import { createPoll } from "ags/time";

// Desktop's draw at the wall, from its GRILLPLATS plug via Home Assistant.
// Entity id follows from naming the plug "Desktop" there
const URL = "http://127.0.0.1:8123/api/states/sensor.desktop_power";
// Long-lived access token, by hand: must not end up in the repo or nix store
const TOKEN_FILE = "$HOME/.config/home-assistant/token";

// Watts, or null (hidden) without token, plug or Home Assistant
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

const watts = createPoll<number | null>(
  null,
  10000,
  [
    "bash",
    "-c",
    // Header through stdin, so the token isn't visible in the process list
    `[ -r "${TOKEN_FILE}" ] || exit 0
     printf 'Authorization: Bearer %s' "$(< "${TOKEN_FILE}")" |
       curl -sf -m 5 -H @- ${URL} || true`,
  ],
  parseWatts,
);

export default function PowerComponent() {
  return (
    <box
      class="bar-item power"
      visible={watts.as((w) => w !== null)}
      tooltipText="Desktop power draw"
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
          label={watts.as((w) => (w === null ? "" : `${Math.round(w)} W`))}
        />
      </box>
    </box>
  );
}
