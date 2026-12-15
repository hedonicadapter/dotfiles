import { type Accessor, createComputed } from "ags";
import app from "ags/gtk3/app";
import Astal from "gi://Astal?version=3.0";
import Gdk from "gi://Gdk?version=3.0";
import Gtk from "gi://Gtk?version=3.0";
import { getMonitorPlugName } from "../util";
import { focusedOutput, offscreen } from "../compositor";
import { screenGap } from "../layout";
import { edge, type Side } from "./frameState";

// CRT tube frame without a shader, in place of the straight Outline frame.
// The screen's outline bulges like a convex tube: every edge bows outward
// into the screen gap, and the corners sit exactly on the corners of the
// straight frame, so the bar and windows inside are never covered. The frame
// line, edge flash and out-of-view glows follow the curve. Content isn't
// warped; that needs a shader. As the gap closes (a window filling the
// screen) the curve flattens with it. Styles: window.Tube in style.scss.nix.
// Off with crtTube = false in session.json
//
// One box can't curve all four edges along their whole length, so the curve
// is two shapes intersected: "tb" boxes bow the top and bottom edges (corners
// are half-width ellipses), "lr" boxes bow the sides. Each frame box blacks
// out what lies outside its own curve. Nesting order matters: every box's
// lines run on past the corners, and the next shape's black hides them:
//   frame-tb > side-top > side-bottom > frame-lr > side-left > side-right > cover

// Corner ellipse height (tb) or width (lr) so the arc passes through the
// frame corner, `gap` in from both edges. `span` is the screen width (tb) or
// height (lr); the ellipse's other radius is half of it
function bowRadius(gap: number, span: number) {
  if (gap < 0.5 || span <= 0) return 0;
  const u = 1 - (2 * gap) / span;
  return gap / (1 - Math.sqrt(1 - u * u));
}

// Inline style for one widget, re-applied when `css` changes
function liveCss(widget: Gtk.Widget, css: Accessor<string>) {
  const provider = new Gtk.CssProvider();
  widget
    .get_style_context()
    .add_provider(provider, Gtk.STYLE_PROVIDER_PRIORITY_USER + 1);
  const load = () =>
    provider.load_from_data(new TextEncoder().encode(css.peek()));
  load();
  widget.connect("destroy", css.subscribe(load));
}

export default function Tube(gdkmonitor: Gdk.Monitor, index: number) {
  const monitorName = getMonitorPlugName(gdkmonitor);
  const gap = screenGap(monitorName);
  const {width, height} = gdkmonitor.get_geometry();

  const tb = gap.as(
    (g) => `* { border-radius: 50% / ${bowRadius(g, width).toFixed(2)}px; }`,
  );
  const lr = gap.as(
    (g) => `* { border-radius: ${bowRadius(g, height).toFixed(2)}px / 50%; }`,
  );

  const active = focusedOutput.as(
    (output) => !!output && output === monitorName,
  );
  const windowClass = createComputed([active, edge], (isActive, side) =>
    ["Tube", isActive ? "active-monitor" : "", isActive && side ? `edge-${side}` : ""]
      .filter(Boolean)
      .join(" "),
  );
  // Out-of-view glow per side, on the focused output only
  const sideClass = (side: Side) =>
    createComputed([active, offscreen], (isActive, byOutput) =>
      isActive && monitorName && byOutput[monitorName]?.[side]
        ? `side side-${side} more`
        : `side side-${side}`,
    );

  return (
    <window
      name={`tube-${index}`}
      class={windowClass}
      gdkmonitor={gdkmonitor}
      exclusivity={Astal.Exclusivity.IGNORE}
      // click-through is not a GObject property — v3 has no clickThrough prop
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
      <box class="frame frame-tb" hexpand vexpand $={(self) => liveCss(self, tb)}>
        <box class={sideClass("top")} hexpand vexpand $={(self) => liveCss(self, tb)}>
          <box class={sideClass("bottom")} hexpand vexpand $={(self) => liveCss(self, tb)}>
            <box class="frame frame-lr" hexpand vexpand $={(self) => liveCss(self, lr)}>
              <box class={sideClass("left")} hexpand vexpand $={(self) => liveCss(self, lr)}>
                <box class={sideClass("right")} hexpand vexpand $={(self) => liveCss(self, lr)}>
                  <box class="cover" hexpand vexpand $={(self) => liveCss(self, tb)} />
                </box>
              </box>
            </box>
          </box>
        </box>
      </box>
    </window>
  );
}
