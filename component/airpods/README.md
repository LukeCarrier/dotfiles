# AirPods

Hands AirPods between this machine and Apple devices, and installs
[LibrePods](https://github.com/librepods-org/librepods) for battery, noise
control and ear detection.

## What's included

- **BlueZ `DeviceID`** set to Apple's (`bluetooth:004C:0000:0000`), which
  unlocks the AirPods' Apple-only features. The AirPods cache this, so re-pair
  them after changing it.
- **`airpods-handoff`** user service, built from
  [xatuke/handoff](https://github.com/xatuke/handoff) with the patches in
  [`package/airpods-handoff/`](../../package/airpods-handoff/).
- **LibrePods**, started by hand (`librepods`).

## How handoff behaves

- The AirPods only come to this machine when a media player starts playing to
  them: to their sink, or, while they have none, to the default output when
  WirePlumber would rank the AirPods above it (it keeps a history of the default
  sinks you've picked). Playing to another output you picked, such as a
  Bluetooth speaker, leaves them alone. Players that report playback on another
  device as their own, such as Spotify with Spotify Connect, are ignored.
- If the AirPods have no audio profile connected here, A2DP is connected first
  so there's a sink to play through. They're only claimed once it exists, and
  only if another device is playing; idle AirPods accept the stream PipeWire
  starts. If it still isn't flowing two seconds later, the stream is restarted.
  After a handoff fails, the next one waits 30 seconds, since players such as
  YouTube report Playing again every few seconds while buffering.
- When another device takes the AirPods, only the players playing to them here
  are paused. The AirPods are taken back when that device stops only if
  something here is still playing to them.
- The daemon only talks to the AirPods while they're connected to this machine,
  and only pages them in two cases, since a page can make the AirPods drop the
  device they're playing from:
  - **A handoff**, when something here starts playing to them.
  - **After they drop this machine** without another device taking them, as they
    do when you take one bud out. They don't answer while the bud is out, so the
    daemon pages them 2 seconds later, then 5 seconds after each failed attempt
    for 2 minutes and every 25 seconds after that, for up to 10 minutes. Once
    they answer it connects A2DP, or hands them whatever is playing here. A play
    whose page fails starts the same retries. It leaves the AirPods alone if a
    device joined them or was playing on them as they dropped this machine, and
    if they drop it again within a minute of it reconnecting.
- Pages are a plain L2CAP connection to the AirPods' SDP server, not a BlueZ
  connection request. When BlueZ's own page times out it tries LE next, and it
  refuses every other connection to the AirPods (`br-connection-busy`) until
  that gives up, which took over 30 seconds here.
- Every machine that runs the daemon needs this version. Earlier versions
  connect to the AirPods when nothing on that machine is playing to them, most
  of them every 30 seconds while the AirPods are away and 2 seconds after the
  AirPods drop them, even when another device took them.

Follow it with `journalctl --user -u airpods-handoff -f`. The log lists the
devices the AirPods report as connected and the routing messages Apple devices
send through them, which shows which device took them.

## blueman's auto-connect

blueman-applet's AutoConnect plugin calls `Device1.Connect()` every 60 seconds
on any listed device that isn't connected, connecting all of its profiles. For
the AirPods that's a page every minute from a machine that isn't playing to
them, so don't list them on any machine. The list is set from the
_Auto-connect_ toggle in blueman-manager's device menu and lives in dconf, so
check it:

```bash
dconf read /org/blueman/plugins/autoconnect/services
# [('34:0E:22:85:EE:AF', '00000000-0000-0000-0000-000000000000')]
```

If the AirPods are the only entry, reset the key to its empty default:

```bash
dconf reset /org/blueman/plugins/autoconnect/services
```

Otherwise write the list back without them, keeping the other tuples:

```bash
dconf write /org/blueman/plugins/autoconnect/services "[('AA:BB:CC:DD:EE:FF', '00000000-0000-0000-0000-000000000000')]"
```

The plugin re-reads the list on every run, so blueman-applet doesn't need a
restart.

[`component/blueman/home.nix`](../blueman/home.nix) turns the plugin off. An
applet that was already running keeps calling it every 60 seconds until it
restarts, because unloading the plugin doesn't stop its timer, so clear the list
as well.

## LibrePods and handoff together

Both use the AirPods' control channel (AACP), and the AirPods reportedly answer
only one session at a time. Whichever connects first gets it: the other sees no
battery or ear detection (LibrePods), or no handoff notifications (the daemon,
which logs `No answer to the handshake` and only tries again when the AirPods
reconnect or something starts playing to them). To hand the channel to
LibrePods:

```bash
systemctl --user stop airpods-handoff
```

Start the service again after quitting LibrePods.

LibrePods also switches the card profile to `off` when both AirPods leave your
ears, and WirePlumber restores that profile the next time they connect. If the
AirPods connect without a sink, the daemon selects A2DP again when it hands
audio over; until then, pick a profile in your mixer.
