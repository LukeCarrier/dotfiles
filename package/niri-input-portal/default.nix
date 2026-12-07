{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  libxkbcommon,
}:
rustPlatform.buildRustPackage {
  pname = "niri-input-portal";
  version = "0.1.0-unstable-2026-10-20";

  src = fetchFromGitHub {
    owner = "Qingswe";
    repo = "niri-input-portal";
    rev = "49f82a63ca53b0137ad4eea08f4cd9d72642a22b";
    hash = "sha256-qk4A9KNU+b4U5lr9Pl4oVSasMDpw0BCwdV4b5vS1U5k=";
  };

  cargoHash = "sha256-UD9jSOyY+p7JbgvfzI1zcRisITFvjGoKWscvqzylldg=";

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ libxkbcommon ];

  postInstall = ''
    dbusService=org.freedesktop.impl.portal.desktop.niri-input.service
    userService=niri-input-portal.service
    install -Dm644 data/niri-input.portal "$out/share/xdg-desktop-portal/portals/niri-input.portal"
    install -Dm644 "data/$dbusService" "$out/share/dbus-1/services/$dbusService"
    install -Dm644 "data/$userService" "$out/lib/systemd/user/$userService"
    substituteInPlace "$out/share/dbus-1/services/$dbusService" "$out/lib/systemd/user/$userService" \
      --replace-fail /usr/lib/niri-input-portal "$out/bin/niri-input-portal"
  '';

  meta = with lib; {
    description = "InputCapture and clipboard portal backend for niri";
    homepage = "https://github.com/Qingswe/niri-input-portal";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "niri-input-portal";
  };
}
