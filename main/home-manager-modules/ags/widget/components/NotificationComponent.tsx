import GLib from "gi://GLib";
import Gio from "gi://Gio";
import Gtk from "gi://Gtk?version=3.0";
import Astal from "gi://Astal?version=3.0";
import Pango from "gi://Pango";
import { createComputed, type Accessor } from "ags";
import Notifd from "gi://AstalNotifd";

const isIcon = (icon: string) => !!Astal.Icon.lookup_icon(icon);
const fileExists = (path: string) => GLib.file_test(path, GLib.FileTest.EXISTS);

// Picture to show: the sender's image, else its app icon. Either can be a
// path, a file:// URI or an icon name
const findImage = (n: Notifd.Notification) =>
  [n.image, n.appIcon]
    .filter(Boolean)
    .map((i) =>
      i.startsWith("file://") ? (Gio.File.new_for_uri(i).get_path() ?? "") : i,
    )
    .find((i) => (i.startsWith("/") ? fileExists(i) : isIcon(i)));

const time = (time: number, format = "%H:%M") =>
  GLib.DateTime.new_from_unix_local(time).format(format)!;

const urgency = (n: Notifd.Notification) => {
  const { LOW, NORMAL, CRITICAL } = Notifd.Urgency;
  switch (n.urgency) {
    case LOW:
      return "low";
    case CRITICAL:
      return "high";
    case NORMAL:
    default:
      return "mid";
  }
};

function escapeHtml(unsafe: string) {
  return unsafe
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#039;");
}

// Bodies may carry markup (<b>, <i>, <u>, <a href>), but plenty of senders
// pass plain text with a bare & or <. A bare & is escaped in place. GtkLabel shows nothing at all for
// markup it can't parse, so check first and fall back to literal text
function bodyMarkup(body: string) {
  const text = body
    .replace(/<img\b[^>]*>/g, "")
    .replace(/<br\s*\/?>/g, "\n")
    .replace(/&(?!(amp|lt|gt|quot|apos|#\d+|#x[\da-fA-F]+);)/g, "&amp;")
    .trim();
  // Links are GtkLabel's, not Pango's: check them as a tag Pango knows
  const checkable = text
    .replace(/<a\s+href=("[^"]*"|'[^']*')\s*>/g, "<span face=$1>")
    .replace(/<\/a>/g, "</span>");
  try {
    Pango.parse_markup(checkable, -1, "\0");
    return text;
  } catch {
    return escapeHtml(body.trim());
  }
}

type Props = {
  notification: Notifd.Notification;
  hovered: Accessor<boolean>;
  visible: Accessor<boolean>;
  // How many other notifications are waiting behind this one
  others: Accessor<number>;
};

export default function NotificationComponent(props: Props) {
  const { notification: n, hovered, visible, others } = props;
  const { START, CENTER, END } = Gtk.Align;

  const image = findImage(n);
  const body = bodyMarkup(n.body);
  // "default" is what clicking the notification does, not a button
  const actions = n.get_actions().filter((a) => a.id !== "default");
  const hasDefault = n.get_actions().some((a) => a.id === "default");

  const onClick = (_: Astal.EventBox, event: Astal.ClickEvent) => {
    if (event.button === Astal.MouseButton.MIDDLE) n.dismiss();
    else if (event.button === Astal.MouseButton.PRIMARY && hasDefault)
      n.invoke("default");
  };

  return (
    <eventbox visible={visible} class={urgency(n)} onClick={onClick}>
      <box vertical>
        <box class="header">
          <label
            class="app-name"
            halign={START}
            valign={CENTER}
            truncate
            maxWidthChars={20}
            label={(n.appName || "Unknown").toUpperCase() + ":"}
          />
          <label
            class="summary"
            halign={START}
            valign={CENTER}
            xalign={0}
            label={n.summary.replace(/\s+/g, " ").trim()}
            // One line in the bar, the whole thing on hover
            truncate={hovered.as((h) => !h)}
            wrap={hovered}
            maxWidthChars={40}
          />
          <label
            class="count"
            valign={CENTER}
            visible={createComputed(
              [hovered, others],
              (h, count) => !h && count > 0,
            )}
            label={others.as((count) => `+${count} `)}
          />
          <label
            class="time"
            hexpand
            halign={END}
            valign={CENTER}
            visible={hovered}
            label={time(n.time) + " "}
          />
          <button
            class="close-button"
            valign={CENTER}
            onClicked={() => n.dismiss()}
            visible={hovered}
          >
            <icon icon="window-close-symbolic" />
          </button>
        </box>
        <box visible={hovered} class="content">
          {image && <icon class="image" valign={START} icon={image} />}
          <box vertical>
            {body && (
              <label
                class="body"
                wrap
                wrapMode={Pango.WrapMode.WORD_CHAR}
                useMarkup
                halign={START}
                xalign={0}
                justifyFill
                maxWidthChars={50}
                label={body}
              />
            )}
            <box class="actions">
              {actions.map((action) => (
                <button onClicked={() => n.invoke(action.id)}>
                  <label label={action.label} />
                </button>
              ))}
            </box>
          </box>
        </box>
      </box>
    </eventbox>
  );
}
