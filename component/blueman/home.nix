{
  # AutoConnect reconnects every device in its list once a minute, which pulls
  # devices away from whatever else they're connected to.
  dconf.settings."org/blueman/general".plugin-list = [
    "!AutoConnect"
    "!ShowConnected"
    "!StatusIcon"
  ];
}
