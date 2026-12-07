{
  deskflow,
  lib,
  wl-clipboard,
}:
deskflow.overrideAttrs (old: {
  patches =
    (old.patches or [ ])
    ++ [
      # deskflow/deskflow#10227: fall back to an external EIS socket when the
      # compositor has no RemoteDesktop portal (e.g. niri). Drops back to the
      # portal unchanged when nothing is listening on the socket.
      ./external-eis-socket.patch

      # deskflow/deskflow#10337 (closed upstream): wl-clipboard backend for
      # compositors without the portal clipboard. Restricted to the socket
      # backend here, so portal sessions keep using the portal clipboard.
      ./wl-clipboard-bridge.patch
    ];

  # WlClipboardBridge shells out to wl-copy/wl-paste.
  qtWrapperArgs = (old.qtWrapperArgs or [ ]) ++ [
    "--prefix PATH : ${lib.makeBinPath [ wl-clipboard ]}"
  ];

  # Its PNG cases need Qt image plugins that are not on the sandbox plugin path.
  checkPhase = lib.replaceStrings
    [ ''--exclude-regex "OSX(KeyState|Clipboard)Tests"'' ]
    [ ''--exclude-regex "OSX(KeyState|Clipboard)Tests|WlClipboardBridgeTests"'' ]
    old.checkPhase;

  meta = old.meta // {
    longDescription = (old.meta.longDescription or "") + ''
      Includes support for an external EIS socket (deskflow/deskflow#10227),
      so client mode works on compositors without the RemoteDesktop portal,
      and a wl-clipboard backend for clipboard sync on that path.
    '';
  };
})
