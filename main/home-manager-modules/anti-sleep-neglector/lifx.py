"""Make sunsetr follow a LIFX group or location.

Polls the bulbs over the LIFX LAN protocol and writes a `lifx` sunsetr preset:
bulb kelvin becomes the colour temperature, bulb brightness maps linearly onto
gamma from LIFX_BRIGHTNESS_FLOOR (bulbs at 0%) to 100% (bulbs at 100%).
Only bulbs that are on count. If every bulb is off, all of them count: an off
bulb still reports its last brightness and kelvin.

Bulbs in Wi-Fi power save miss broadcasts for 15 s and more, so once a bulb
has answered it is also asked at its own address, which the access point
delivers reliably. Replies still get lost, so each bulb's last reply is kept
for FORGET_AFTER seconds; otherwise a bulb would drop out of the average and
the display would jump between its colour and the other bulbs'.

While the bulbs answer, a marker in $XDG_RUNTIME_DIR tells the
anti-sleep-neglector monitor to leave sunsetr alone. When they stop answering
the marker is removed and the monitor goes back to its per-period presets.

Bulbs reply to the port the query came from, so LIFX_PORT must be open in the
firewall: replies to a broadcast never match conntrack.

Tunables (env):
  LIFX_GROUP             group or location label, case-insensitive (default "home")
  LIFX_INTERVAL          seconds between polls (default 5)
  LIFX_BRIGHTNESS_FLOOR  gamma % with the group at 0% brightness (default 70)
  LIFX_ADDRESSES         space-separated broadcast or bulb addresses
                         (default 255.255.255.255)
  LIFX_PORT              local UDP port (default 56700)
  LIFX_SUNSETR_BASE      sunsetr.toml without static_temp/static_gamma (required)
"""

import os
import random
import select
import signal
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

GROUP = os.environ.get("LIFX_GROUP", "home").casefold()
INTERVAL = float(os.environ.get("LIFX_INTERVAL", "5"))
FLOOR = int(os.environ.get("LIFX_BRIGHTNESS_FLOOR", "70"))
# Some access points drop 255.255.255.255; subnet broadcast or bulb IPs work there
ADDRESSES = os.environ.get("LIFX_ADDRESSES", "255.255.255.255").split()
PORT = int(os.environ.get("LIFX_PORT", "56700"))
BASE = Path(os.environ["LIFX_SUNSETR_BASE"]).read_text().rstrip("\n") + "\n"

PRESET = "lifx"
CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
PRESET_FILE = CONFIG_HOME / "sunsetr/presets" / PRESET / "sunsetr.toml"
MARKER = Path(os.environ["XDG_RUNTIME_DIR"]) / "anti-sleep-neglector-lifx"

# Seconds without an answer before a bulb is forgotten; with none left, the
# monitor takes back over. 15 s was too short: a bulb kept dropping out.
FORGET_AFTER = 120
MISSES = max(3, round(FORGET_AFTER / INTERVAL))
# How long to collect replies to one query
REPLY_WINDOW = 1.0

BULB_PORT = 56700
GET_LOCATION, STATE_LOCATION = 48, 50
GET_GROUP, STATE_GROUP = 51, 53
LIGHT_GET, LIGHT_STATE = 101, 107
LABELS = {STATE_LOCATION: "location", STATE_GROUP: "group"}
HEADER = 36
# Echoed in replies; filters out other clients' traffic and our own broadcasts
SOURCE = random.randint(2, 0xFFFFFFFF)


def packet(msg_type):
    # Frame: size, protocol 1024 | addressable | tagged (all devices), source
    frame = struct.pack("<HHI", HEADER, 1024 | 0x1000 | 0x2000, SOURCE)
    # Frame address: target (zero = all), reserved, flags, sequence
    address = struct.pack("<8s6sBB", bytes(8), bytes(6), 0, 0)
    # Protocol header: reserved, type, reserved
    return frame + address + struct.pack("<QHH", 0, msg_type, 0)


def query(sock, bulb_ips):
    """Return {mac: {"location", "group", "state": (brightness, kelvin), "on", "ip"}}.

    Asks ADDRESSES and each bulb_ips address. Brightness is 16-bit. A bulb may
    lack keys whose reply got lost.
    """
    for msg_type in (GET_LOCATION, GET_GROUP, LIGHT_GET):
        for address in ADDRESSES:
            sock.sendto(packet(msg_type), (address, BULB_PORT))
        for address in bulb_ips:
            try:
                sock.sendto(packet(msg_type), (address, BULB_PORT))
            except OSError:
                # Bulb gone or moved; the broadcast still finds it
                pass

    bulbs = {}
    deadline = time.monotonic() + REPLY_WINDOW
    while (left := deadline - time.monotonic()) > 0:
        if not select.select([sock], [], [], left)[0]:
            break
        data, (ip, _) = sock.recvfrom(1024)
        if len(data) < HEADER or struct.unpack_from("<I", data, 4)[0] != SOURCE:
            continue
        mac = data[8:14]
        msg_type = struct.unpack_from("<H", data, 32)[0]
        if msg_type in LABELS and len(data) >= HEADER + 48:
            # Payload: uuid[16], label[32], updated_at
            label = data[HEADER + 16:HEADER + 48].split(b"\0", 1)[0]
            bulb = bulbs.setdefault(mac, {"ip": ip})
            bulb[LABELS[msg_type]] = label.decode(errors="replace").strip()
        elif msg_type == LIGHT_STATE and len(data) >= HEADER + 12:
            # Payload: hue, saturation, brightness, kelvin, reserved, power, ...
            _, _, brightness, kelvin, _, power = struct.unpack_from(
                "<4HhH", data, HEADER)
            bulb = bulbs.setdefault(mac, {"ip": ip})
            bulb["state"] = (brightness, kelvin)
            bulb["on"] = power > 0
    return bulbs


def remember(known, bulbs, poll):
    """Merge one poll's replies into known, so a lost reply keeps the old values.

    A bulb is dropped once MISSES polls pass without a light state from it.
    """
    for mac, bulb in bulbs.items():
        entry = known.setdefault(mac, {"seen": poll})
        entry.update(bulb)
        if "state" in bulb:
            entry["seen"] = poll
    for mac in [m for m, b in known.items() if poll - b["seen"] >= MISSES]:
        del known[mac]


def followed(group):
    """States of the bulbs that are on; of all of them if none is on."""
    return [b["state"] for b in group if b["on"]] or [b["state"] for b in group]


def matches(bulb):
    labels = (bulb.get("group", ""), bulb.get("location", ""))
    return "state" in bulb and GROUP in (label.casefold() for label in labels)


def describe(bulbs):
    """Say why no bulb matched, so a wrong label or blocked replies show in the log."""
    if not bulbs:
        return "no LIFX bulbs answered (firewall, other subnet, or client isolation)"
    seen = sorted({
        f"{b.get('location', '?')} / {b.get('group', '?')}" for b in bulbs.values()
    })
    return (f"{len(bulbs)} bulbs answered, none in {GROUP!r}. "
            f"Seen (location / group): {'; '.join(seen)}")


def sunsetr_running():
    # `sunsetr preset` without a running instance starts sunsetr in the foreground
    cmd = ["systemctl", "--user", "is-active", "-q", "sunsetr.service"]
    return subprocess.run(cmd).returncode == 0


def active_preset():
    cmd = ["sunsetr", "preset", "active"]
    return subprocess.run(cmd, capture_output=True, text=True).stdout.strip()


def write_preset(temp, gamma):
    PRESET_FILE.parent.mkdir(parents=True, exist_ok=True)
    tmp = PRESET_FILE.with_suffix(".tmp")
    tmp.write_text(f"{BASE}static_temp = {temp}\nstatic_gamma = {gamma}\n")
    tmp.replace(PRESET_FILE)


def sync(bulbs, last):
    """Apply the group's average; return the (temp, gamma) written."""
    brightness = sum(b for b, _ in bulbs) / len(bulbs) / 0xFFFF
    kelvin = sum(k for _, k in bulbs) / len(bulbs)
    values = (
        min(max(round(kelvin / 50) * 50, 1000), 20000),
        min(max(round(FLOOR + (100 - FLOOR) * brightness), 10), 100),
    )
    if values != last:
        write_preset(*values)
        print(f"temp {values[0]} K, gamma {values[1]}%", flush=True)

    MARKER.touch()
    # Same name twice toggles back to default, so only switch when needed
    if sunsetr_running() and active_preset() != PRESET:
        subprocess.run(["sunsetr", "preset", PRESET], timeout=10)
    return values


def release():
    """Hand sunsetr back to the monitor's per-period presets."""
    MARKER.unlink(missing_ok=True)
    cmd = ["systemctl", "--user", "start", "--no-block",
           "anti-sleep-neglector-monitor.service"]
    subprocess.run(cmd)


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    sock.bind(("", PORT))

    print(f"polling {' '.join(ADDRESSES)} for {GROUP!r} every {INTERVAL:g}s",
          flush=True)
    known, poll, last, status = {}, 0, None, None
    try:
        while True:
            poll += 1
            try:
                ips = sorted({b["ip"] for b in known.values() if "ip" in b})
                remember(known, query(sock, ips), poll)
                error = None
            except OSError as e:
                # No network yet, interface down
                remember(known, {}, poll)
                error = f"query failed: {e}"
            group = [b for b in known.values() if matches(b)]
            states = followed(group)
            on = sum(b["on"] for b in group)
            if not states:
                new_status = error or describe(known)
            elif on:
                new_status = f"following the {on} of {len(group)} bulbs in {GROUP!r} that are on"
            else:
                new_status = f"all {len(group)} bulbs in {GROUP!r} are off, following them anyway"
            # Log changes only, not every poll
            if new_status != status:
                print(new_status, flush=True)
                status = new_status

            if states:
                last = sync(states, last)
            elif MARKER.exists():
                # No bulb in the group has answered for MISSES polls
                print("handing back to per-period presets", flush=True)
                release()
            time.sleep(INTERVAL)
    finally:
        # Monitor takes over on its next tick
        MARKER.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
