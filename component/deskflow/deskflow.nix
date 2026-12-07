{ pkgs, ... }:
let
  inherit (pkgs) deskflow eis-bridge;
in
{
  home.packages = [
    deskflow
    eis-bridge
  ];

  # niri has no RemoteDesktop portal, so deskflow-core client mode bypasses the
  # portal (deskflow/deskflow#10227) and sends libei events to this socket.
  # eis-bridge replays them through uinput, which niri treats as real hardware.
  systemd.user.services.eis-bridge = {
    Unit = {
      Description = "EIS to uinput bridge for deskflow client mode";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${eis-bridge}/bin/eis-bridge";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install.WantedBy = [ "graphical-session.target" ];
  };
}
