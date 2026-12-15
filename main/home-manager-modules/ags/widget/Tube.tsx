import app from "ags/gtk3/app";
import Astal from "gi://Astal?version=3.0";
import Gdk from "gi://Gdk?version=3.0";

// CRT tube look without a shader: rounded screen corners, darkening towards
// the edges and a faint sheen, drawn by CSS (window.Tube in style.scss.nix)
// over everything at the real screen corners. Nothing is warped; lines stay
// straight. Click-through. Off with crtTube = false in session.json
export default function Tube(gdkmonitor: Gdk.Monitor, index: number) {
  return (
    <window
      name={`tube-${index}`}
      class="Tube"
      gdkmonitor={gdkmonitor}
      exclusivity={Astal.Exclusivity.IGNORE}
      $={(self) => Astal.widget_set_click_through(self, true)}
      layer={Astal.Layer.OVERLAY}
      anchor={
        Astal.WindowAnchor.TOP |
        Astal.WindowAnchor.LEFT |
        Astal.WindowAnchor.RIGHT |
        Astal.WindowAnchor.BOTTOM
      }
      application={app}
    >
      <box class="glass" hexpand vexpand />
    </window>
  );
}
