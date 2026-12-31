import Gtk from "gi://Gtk?version=3.0";
import Notifd, { type Notification } from "gi://AstalNotifd";
import NotificationComponent from "../NotificationComponent";
import { createComputed, createState, For, onCleanup } from "ags";

const BLACKLIST = ["Spotify"];
// Newest ones listed on hover; the footer counts the rest
const MAX_SHOWN = 8;

// rev forces a rebuild when a notification is replaced under the same id
type Entry = { id: number; rev: number; notification: Notification };

const isShown = (n: Notification) => !BLACKLIST.includes(n.appName);

export default function NotificationsComponent() {
  const notifd = Notifd.get_default();
  const [hovered, setHovered] = createState(false);

  // newest first. <For> builds each child in its own scope, so the reactive
  // props inside NotificationComponent get disposed when it is removed.
  // Starts from what the daemon still holds: it keeps unresolved
  // notifications across restarts, and hotplug builds a new bar
  let rev = 0;
  const initial: Entry[] = notifd
    .get_notifications()
    .filter(isShown)
    .sort((a, b) => b.time - a.time || b.id - a.id)
    .map((notification) => ({ id: notification.id, rev: ++rev, notification }));

  const [entries, setEntries] = createState(initial);
  const [latestId, setLatestId] = createState(initial[0]?.id ?? -1);
  // How many besides the latest
  const [others, setOthers] = createState(Math.max(0, initial.length - 1));

  // Entries go last. The rows are bound to the other two, and must hear about
  // the change before <For> destroys the removed one
  const update = (next: Entry[]) => {
    setLatestId(next[0]?.id ?? -1);
    setOthers(Math.max(0, next.length - 1));
    setEntries(next);
  };

  const notified = notifd.connect("notified", (_, id) => {
    const notification = notifd.get_notification(id);
    if (!notification || !isShown(notification)) return;

    update([
      { id, rev: ++rev, notification },
      ...entries.peek().filter((e) => e.id !== id),
    ]);
  });

  const resolved = notifd.connect("resolved", (_, id) => {
    update(entries.peek().filter((e) => e.id !== id));
    // The panel vanishes from under the pointer, so no leave event comes
    if (entries.peek().length === 0) setHovered(false);
  });

  onCleanup(() => {
    notifd.disconnect(notified);
    notifd.disconnect(resolved);
  });

  // The daemon's list, not entries: it also holds the blacklisted ones
  const clearAll = () => notifd.get_notifications().forEach((n) => n.dismiss());

  return (
    <eventbox
      class="bar-item notifications"
      onHover={() => setHovered(true)}
      onHoverLost={() => setHovered(false)}
    >
      <box vertical class="panel">
        <box vertical>
          <For
            each={entries.as((all) => all.slice(0, MAX_SHOWN))}
            id={(e) => `${e.id}:${e.rev}`}
          >
            {(entry) => (
              <NotificationComponent
                notification={entry.notification}
                hovered={hovered}
                others={others}
                visible={createComputed(
                  [latestId, hovered],
                  (latest, isHovered) => isHovered || latest === entry.id,
                )}
              />
            )}
          </For>
        </box>
        <box
          class="footer"
          visible={createComputed(
            [others, hovered],
            (count, isHovered) => isHovered && count > 0,
          )}
        >
          <label
            visible={entries.as((all) => all.length > MAX_SHOWN)}
            label={entries.as((all) => `+${all.length - MAX_SHOWN} MORE`)}
          />
          <button hexpand halign={Gtk.Align.END} onClicked={clearAll}>
            <label label="CLEAR ALL" />
          </button>
        </box>
      </box>
    </eventbox>
  );
}
