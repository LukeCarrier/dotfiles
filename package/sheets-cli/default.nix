{
  bun,
  fetchFromGitHub,
  lib,
  stdenvNoCC,
  writableTmpDirAsHomeHook,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "sheets-cli";
  version = "1.0.2";

  src = fetchFromGitHub {
    owner = "gmickel";
    repo = "sheets-cli";
    tag = "v${finalAttrs.version}";
    hash = "sha256-EWjA8G3pGF/ntrCbwB+FoGucvtIMTkQJ8IKNFMLjpvo=";
  };

  strictDeps = true;
  __structuredAttrs = true;

  nativeBuildInputs = [
    bun
    writableTmpDirAsHomeHook
  ];

  # `bun build --compile` embeds the JS bundle in the executable; stripping removes it.
  dontStrip = true;

  configurePhase = ''
    runHook preConfigure
    cp -R ${finalAttrs.passthru.nodeModules}/node_modules node_modules
    runHook postConfigure
  '';

  buildPhase = ''
    runHook preBuild
    bun run build:deterministic
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 dist/sheets-cli $out/bin/sheets-cli
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    $out/bin/sheets-cli --version
    $out/bin/sheets-cli --help >/dev/null
    runHook postInstallCheck
  '';

  passthru.nodeModules = stdenvNoCC.mkDerivation {
    pname = "${finalAttrs.pname}-node-modules";
    inherit (finalAttrs)
      version
      src
      strictDeps
      __structuredAttrs
      ;

    nativeBuildInputs = [
      bun
      writableTmpDirAsHomeHook
    ];

    dontConfigure = true;
    dontFixup = true;

    buildPhase = ''
      runHook preBuild
      export BUN_INSTALL_CACHE_DIR=$(mktemp -d)
      bun install \
        --force \
        --frozen-lockfile \
        --ignore-scripts \
        --no-progress \
        --production \
        --os="*" \
        --cpu="*" \
        --linker=isolated
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out
      mv node_modules $out/
      runHook postInstall
    '';

    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    outputHash = "sha256-VKYD7yqX+5E+WRR21t/aF5ZS2p56WBRmDO0kxgKeJOw=";
  };

  meta = {
    description = "Composable Google Sheets CLI for humans and agents";
    homepage = "https://github.com/gmickel/sheets-cli";
    license = lib.licenses.mit;
    mainProgram = "sheets-cli";
    inherit (bun.meta) platforms;
  };
})
