import Gtk from "gi://Gtk?version=3.0";
import GLib from "gi://GLib?version=2.0";
import { createState } from "ags";
import { createPoll } from "ags/time";

const temperature = createPoll(
  0,
  5000,
  `bash -c '
      # AMD desktops expose CPU temp only via hwmon, not thermal zones
      for hw in /sys/class/hwmon/hwmon*; do
        case $(cat "$hw/name") in
          k10temp|zenpower)
            echo $(( $(cat "$hw/temp1_input") / 1000 ))
            exit 0
            ;;
        esac
      done

      max_temp=0
      for zone in /sys/class/thermal/thermal_zone*/temp; do
        temp=$(cat "$zone")
        if (( temp > max_temp )); then
          max_temp=$temp
        fi
      done
      echo $((max_temp / 1000))
  '`,
  (out) => Number(out.trim()) || 0,
);

// CPU_FAN header (fan2) on Nuvoton NCT67xx boards; 0 when absent, e.g. laptop
const fanRpm = createPoll(
  0,
  5000,
  `bash -c '
      for hw in /sys/class/hwmon/hwmon*; do
        case $(cat "$hw/name") in
          nct67*)
            cat "$hw/fan2_input"
            exit 0
            ;;
        esac
      done
      echo 0
  '`,
  (out) => Number(out.trim()) || 0,
);

// Seconds per turn: follows real RPM when known, else temperature
function turnSeconds(rpm: number, temp: number): number {
  if (rpm > 0) return rpm < 900 ? 2 : rpm < 1250 ? 1.5 : 1;
  return temp < 40 ? 2 : temp < 70 ? 1.5 : 1;
}

// The fan turns in FAN_STEPS steps from a timer. An endless CSS animation keeps
// GTK's frame clock running on every screen refresh, even between steps; the bar
// cost 3 W on the GPU that way at 240 Hz
const FAN_STEPS = 8;
const [fanStep, setFanStep] = createState(0);
function turnFan() {
  setFanStep((fanStep.get() + 1) % FAN_STEPS);
  const ms = Math.round(
    (turnSeconds(fanRpm.get(), temperature.get()) * 1000) / FAN_STEPS,
  );
  GLib.timeout_add(GLib.PRIORITY_DEFAULT_IDLE, ms, () => {
    turnFan();
    return GLib.SOURCE_REMOVE;
  });
}

turnFan();

export default function TemperatureComponent() {
  return (
    <box
      class="bar-item temperature"
      tooltipText={fanRpm.as((r) => (r > 0 ? `${r} RPM` : ""))}
    >
      <box
        valign={Gtk.Align.CENTER}
        halign={Gtk.Align.CENTER}
        class={temperature.as((t) => {
          switch (true) {
            case t < 40:
              return "low";
            case t < 70:
              return "mid";
            default:
              return "high";
          }
        })}
      >
        <label
          valign={Gtk.Align.CENTER}
          label={temperature.as((t) => t.toString() + "°")}
          class="temperature-label"
        />
        <icon
          class={fanStep.as((step) => `fan step-${step}`)}
          icon="fan-symbolic"
          valign={Gtk.Align.CENTER}
          halign={Gtk.Align.CENTER}
        />
      </box>
    </box>
  );
}
