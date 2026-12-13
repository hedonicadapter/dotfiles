import Gtk from "gi://Gtk?version=3.0";
import { keyboardMode } from "../../../keyboard";

// Latched keyboard mode (Charybdis GAME layer); hidden on the base layer
export default function KeyboardModeComponent() {
  return (
    <box
      class="bar-item keyboard-mode"
      visible={keyboardMode.as((mode) => mode !== null)}
      tooltipText="Keyboard mode"
      valign={Gtk.Align.CENTER}
    >
      <box class="main" valign={Gtk.Align.CENTER}>
        <icon
          class="spaced-icon"
          icon="kb-pixel-symbolic"
          valign={Gtk.Align.CENTER}
        />
        <label valign={Gtk.Align.CENTER} label={keyboardMode.as((mode) => mode ?? "")} />
      </box>
    </box>
  );
}
