{
  lib,
  stdenv,
  beelding,
  copyDesktopItems,
  libdecor,
  makeDesktopItem,
  pkg-config,
  runtimeLibraries,
  sqlite,
  zig,
}:

let
  pname = "budge";
  version = "0.0.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./build.zig
      ./build.zig.zon
      ./src
    ];
  };
  copyBeelding = ''
    cp --recursive --no-preserve=mode ${beelding} beelding
  '';
  dependencies = stdenv.mkDerivation {
    inherit src version;
    pname = "${pname}-zig-deps";

    nativeBuildInputs = [ zig ];
    dontUseZigBuild = true;
    dontUseZigCheck = true;
    dontUseZigInstall = true;
    dontFixup = true;

    postUnpack = copyBeelding;
    buildPhase = ''
      export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
      zig fetch ${libdecor.src}
      zig build --list-steps
    '';
    installPhase = ''
      mv zig-pkg $out
    '';

    outputHash = "sha256-DYkUAeE2S7PI1StfuQwXpKmHUPJi6NLV0AVJOIKK3Nw=";
    outputHashMode = "recursive";
  };
in
stdenv.mkDerivation {
  inherit pname src version;

  zigReleaseMode = "safe";

  nativeBuildInputs = [
    copyDesktopItems
    pkg-config
    zig
  ];
  buildInputs = [ sqlite ];
  dontUseZigCheck = true;

  postUnpack = copyBeelding;
  preBuild = ''
    ln --symbolic ${dependencies} zig-pkg
  '';
  postInstall = ''
    install -D --mode=644 src/assets/icons/budge.svg $out/share/icons/hicolor/scalable/apps/net.crockeo.budge.svg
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
    description = "Budget by category";
    mainProgram = "budge";
    platforms = lib.platforms.linux;
  };
}
