import app from "ags/gtk3/app";
import Astal from "gi://Astal?version=3.0";
import Gdk from "gi://Gdk?version=3.0";

// CRT tube look without a shader, drawn by CSS (window.Tube in
// style.scss.nix) over everything: the screen's outline bulges like a convex
// tube, with dome shading. The content itself isn't warped; lines stay
// straight. Two nested boxes, because one box can't curve all four sides
// along their whole length: .bow-tb bows the top and bottom edges, .bow-lr
// the sides, and each blacks out what lies outside its own curve.
// Click-through. Off with crtTube = false in session.json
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
      <box class="bow-tb" hexpand vexpand>
        <box class="bow-lr" hexpand vexpand />
      </box>
    </window>
  );
}
