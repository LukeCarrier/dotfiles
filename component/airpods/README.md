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

- The AirPods only come to this machine when a media player starts playing
  audio *here*. Players that report playback on another device as their own,
  such as Spotify with Spotify Connect, are ignored.
- If the AirPods have no audio profile connected here, A2DP is connected first
  so there's a sink to play through; the claim is only sent once it exists.
- When another device takes the AirPods, only the players producing audio here
  are paused. The AirPods are taken back when that device stops only if
  something here is still playing.
- The control channel is only opened while BlueZ reports the AirPods connected.
  The daemon never pages them just to listen for notifications.

Follow it with `journalctl --user -u airpods-handoff -f`.

## Stop blueman reconnecting the AirPods

blueman-applet's AutoConnect plugin calls `Device1.Connect()` every 60 seconds
on any listed device that isn't connected. For AirPods that's in use by a
phone, this pulls them over to this machine. The list is set from
blueman-manager's _Auto connect_ toggle and lives in dconf, so check it:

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
restart. Don't re-enable _Auto connect_ for the AirPods afterwards.

## LibrePods and handoff together

Both use the AirPods' control channel (AACP), and the AirPods reportedly answer
only one session at a time. Whichever connects first gets it: the other sees no
battery or ear detection (LibrePods), or no handoff notifications (the daemon,
which logs `No answer to the handshake` and only tries again when the AirPods
reconnect or something starts playing here). To hand the channel to LibrePods:

```bash
systemctl --user stop airpods-handoff
```

Start the service again after quitting LibrePods.

LibrePods also switches the card profile to `off` when both AirPods leave your
ears, and WirePlumber restores that profile the next time they connect. If the
AirPods connect without a sink, the daemon selects A2DP again when it hands
audio over; until then, pick a profile in your mixer.
