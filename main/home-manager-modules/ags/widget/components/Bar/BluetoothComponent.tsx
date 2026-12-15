import Bluetooth, { type Device } from "gi://AstalBluetooth";
import { createBinding, createComputed } from "ags";
import Gtk from "gi://Gtk?version=3.0";

const bluetooth = Bluetooth.get_default();

export default function () {
  const powered = createBinding(bluetooth, "is-powered");
  const connected = createBinding(bluetooth, "is-connected");
  const devices = createBinding(bluetooth, "devices");

  const connectedPoweredIcon = createComputed(
    [connected, powered],
    (c: boolean, p: boolean) => {
      if (!p) return "bt-off-symbolic";
      if (c) return "bt-connected-symbolic";
      return "bt-powered-symbolic";
    },
  );

  const connectedPoweredLabel = createComputed(
    [connected, powered, devices],
    (c: boolean, p: boolean, ds: Device[]) => {
      if (!p) return "OFF";
      if (c) return `${ds.filter((d: Device) => d.connected).length}`;
      return "ON";
    },
  );

  return (
    // END, as for audio: the device list below widens this column leftwards,
    // so pin the icon to the edge that doesn't move
    <box class="bar-item bluetooth" halign={Gtk.Align.END}>
      <box
        class={powered.as((b) => (b ? "main" : "main low"))}
        halign={Gtk.Align.START}
        valign={Gtk.Align.CENTER}
      >
        <icon
          class="spaced-icon"
          icon={connectedPoweredIcon}
          valign={Gtk.Align.CENTER}
        />
        <label
          label={connectedPoweredLabel}
          halign={Gtk.Align.START}
          valign={Gtk.Align.CENTER}
        />
      </box>
    </box>
  );
}
