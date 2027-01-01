import app from "ags/gtk3/app";
import Astal from "gi://Astal?version=3.0";
import Gtk from "gi://Gtk?version=3.0";
import Gdk from "gi://Gdk?version=3.0";
import TimeComponent from "./components/Bar/TimeComponent";
import SysTrayComponent from "./components/Bar/SysTrayComponent";
import WifiComponent from "./components/Bar/WifiComponent";
import WorkspaceComponent from "./components/Bar/WorkspaceComponent";
import TitleComponent from "./components/Bar/TitleComponent";
import NotificationsComponent from "./components/Bar/NotificationsComponent";
import AudioComponent from "./components/Bar/AudioComponent";
import MediaComponent from "./components/Bar/MediaComponent";
import TemperatureComponent from "./components/Bar/TemperatureComponent";
import PowerComponent from "./components/Bar/PowerComponent";
import BluetoothComponent from "./components/Bar/BluetoothComponent";
import KeyboardBatteryComponent from "./components/Bar/KeyboardBatteryComponent";
import KeyboardModeComponent from "./components/Bar/KeyboardModeComponent";
import { getMonitorPlugName } from "../util";
import NoiseComponent from "./components/Bar/NoiseComponent";
import MinReproComponent from "./components/Bar/MinReproComponent";
import AudioSettingsComponent, {
  setAudioSettings,
} from "./components/Bar/AudioSettingsComponent";
import BluetoothSettingsComponent, {
  setBluetoothSettings,
} from "./components/Bar/BluetoothSettingsComponent";
import RecordingComponent from "./components/Bar/RecordingComponent";
import { focusedOutput, onHyprland } from "../compositor";
import { reserveBarSpace, screenGap } from "../layout";

export default function Bar(gdkmonitor: Gdk.Monitor, index: number) {
  const { START, END } = Gtk.Align;
  const monitorName = getMonitorPlugName(gdkmonitor);
  const gap = screenGap(monitorName);

  return (
    <window
      name={`bar-${index}`}
      class={focusedOutput.as((output) =>
        output && output === monitorName ? "Bar active-monitor" : "Bar",
      )}
      gdkmonitor={gdkmonitor}
      marginTop={gap}
      marginLeft={gap}
      marginRight={gap}
      exclusivity={Astal.Exclusivity.EXCLUSIVE}
      $={(self) => reserveBarSpace(self, monitorName)}
      // Hyprland gives an ON_DEMAND bar the keyboard on hover, and while it has
      // it, new windows don't get focus. Nothing in the bar takes typing
      keymode={onHyprland ? Astal.Keymode.NONE : Astal.Keymode.ON_DEMAND}
      anchor={
        Astal.WindowAnchor.TOP |
        Astal.WindowAnchor.LEFT |
        Astal.WindowAnchor.RIGHT
      }
      application={app}
    >
      <centerbox
        class="bar-items"
        valign={START}
        // GTK3 gives an expanding center widget the bar width minus twice the
        // wider side, so the title stays centered and ellipsizes. hexpand
        // isn't enough: set_center_widget packs it with expand=false
        $={(self) => {
          const center = self.get_center_widget();
          if (center)
            self.set_child_packing(center, true, true, 0, Gtk.PackType.START);
        }}
      >
        <box
          $type="start"
          vexpand={false}
          class="left"
          hexpand
          halign={START}
          valign={START}
        >
          <box valign={START}>
            <WorkspaceComponent monitor={monitorName} />
          </box>

          <box valign={START}>
            <SysTrayComponent />
          </box>

          <box valign={START}>
            <MediaComponent />
          </box>

          <box valign={START}>
            <NoiseComponent />
          </box>
        </box>

        <box $type="center" class="center" hexpand valign={START}>
          <TitleComponent />
        </box>

        <box $type="end" class="right" hexpand halign={END} valign={START}>
          {/*<box valign={START} vertical>
            <MinReproComponent />
          </box>*/}
          <box valign={START} vertical>
            <RecordingComponent />
          </box>
          <box valign={START} vertical>
            <NotificationsComponent />
          </box>
          <eventbox
            onHover={() => setAudioSettings(true)}
            onHoverLost={() => setAudioSettings(false)}
            valign={START}
          >
            <box vertical>
              <AudioComponent />
              <AudioSettingsComponent />
            </box>
          </eventbox>
          <box valign={START} vertical>
            <TemperatureComponent />
          </box>
          <box valign={START} vertical>
            <PowerComponent />
          </box>
          <box valign={START} vertical>
            <KeyboardModeComponent />
          </box>
          <box valign={START} vertical>
            <KeyboardBatteryComponent />
          </box>
          <eventbox
            onHover={() => setBluetoothSettings(true)}
            onHoverLost={() => setBluetoothSettings(false)}
            valign={START}
          >
            <box vertical>
              <BluetoothComponent />
              <BluetoothSettingsComponent />
            </box>
          </eventbox>
          <box valign={START} vertical>
            <WifiComponent />
          </box>
          <box valign={START} vertical>
            <TimeComponent />
          </box>
        </box>
      </centerbox>
    </window>
  );
}
