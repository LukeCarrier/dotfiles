# Rebuilds the in-tree typec_ucsi module with patches against the cached
# kernel, so patching it doesn't force a full kernel build. depmod prefers
# modules under updates/ to the kernel's own copy.
{
  stdenv,
  kernel,
  kernelModuleMakeFlags,
  patches ? [ ],
}:
let
  modulePath = "drivers/usb/typec/ucsi";
in
stdenv.mkDerivation {
  pname = "typec-ucsi";
  inherit (kernel) src version;
  inherit patches;

  unpackPhase = ''
    runHook preUnpack
    tar -xf "$src" --strip-components=1 --wildcards '*/${modulePath}/*'
    runHook postUnpack
  '';

  nativeBuildInputs = kernel.moduleBuildDependencies;

  makeFlags = kernelModuleMakeFlags ++ [
    "-C"
    "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
    "M=$(NIX_BUILD_TOP)/${modulePath}"
  ];

  buildFlags = [ "modules" ];

  installFlags = [
    "INSTALL_MOD_PATH=$(out)"
    "INSTALL_MOD_DIR=updates"
  ];
  installTargets = [ "modules_install" ];

  # The directory also builds ucsi_acpi and friends; keep the kernel's copies.
  postInstall = ''
    find "$out/lib/modules" -type f ! -name 'typec_ucsi.ko*' -delete
  '';
}
