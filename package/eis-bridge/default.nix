{
  lib,
  stdenv,
  fetchFromGitHub,
  pkg-config,
  libei,
  libxkbcommon,
}:
stdenv.mkDerivation {
  pname = "eis-bridge";
  version = "0-unstable-2026-10-06";

  src = fetchFromGitHub {
    owner = "adrianratajczak";
    repo = "eis-bridge";
    rev = "1815fa19c7995bc8209904073bb0b9debb83d616";
    hash = "sha256-FIKdixVN3jsAZCcnkOtKSc8nLgCQzXpejkQN9yJctPE=";
  };

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    libei
    libxkbcommon
  ];

  patches = [ ./takeover-client.patch ];

  makeFlags = [ "CC=cc" ];

  installPhase = ''
    runHook preInstall
    install -Dm755 eis-bridge $out/bin/eis-bridge
    runHook postInstall
  '';

  strictDeps = true;

  meta = with lib; {
    description = "Minimal EIS server replaying emulated input through Linux uinput";
    homepage = "https://github.com/adrianratajczak/eis-bridge";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "eis-bridge";
  };
}
