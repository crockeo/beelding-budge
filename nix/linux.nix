{
  lib,
  stdenv,
  beelding,
  callPackage,
  copyDesktopItems,
  libdecor,
  makeDesktopItem,
  runtimeLibraries,
  zig,
}:

let
  core = callPackage ./core.nix {
    inherit beelding zig;
    dependenciesHash = "sha256-DYkUAeE2S7PI1StfuQwXpKmHUPJi6NLV0AVJOIKK3Nw=";
    extraDependencies = [ libdecor.src ];
  };
in
stdenv.mkDerivation {
  pname = "budge";
  inherit (core) version;

  dontUnpack = true;

  nativeBuildInputs = [ copyDesktopItems ];

  installPhase = ''
    runHook preInstall

    install -D --mode=755 --target-directory=$out/bin ${core}/bin/budge ${core}/bin/budge-import
    install -D --mode=644 ${../src/assets/icons/budge.svg} $out/share/icons/hicolor/scalable/apps/net.crockeo.budge.svg

    runHook postInstall
  '';
  postFixup = ''
    patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} $out/bin/budge $out/bin/budge-import
    patchelf --add-rpath ${lib.makeLibraryPath runtimeLibraries} $out/bin/budge
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "net.crockeo.budge";
      desktopName = "Budge";
      comment = "Budget by category";
      exec = "budge";
      icon = "net.crockeo.budge";
      categories = [ "Office" "Finance" ];
    })
  ];

  meta = {
    inherit (core.meta) description mainProgram;
    platforms = lib.platforms.linux;
  };
}
