{
  deskflow,
  lib,
}:
deskflow.overrideAttrs (old: {
  # deskflow/deskflow#10227: fall back to an external EIS socket when the
  # compositor has no RemoteDesktop portal (e.g. niri). Drops back to the
  # portal unchanged when nothing is listening on the socket.
  patches = (old.patches or [ ]) ++ [ ./external-eis-socket.patch ];

  meta = old.meta // {
    longDescription = (old.meta.longDescription or "") + ''
      Includes support for an external EIS socket (deskflow/deskflow#10227),
      so client mode works on compositors without the RemoteDesktop portal.
    '';
  };
})
