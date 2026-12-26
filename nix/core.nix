{
  lib,
  stdenv,
  beelding,
  dependenciesHash,
  extraDependencies ? [ ],
  pkg-config,
  sqlite,
  zig,
}:

let
  pname = "budge-core";
  version = "0.0.0";
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../build.zig
      ../build.zig.zon
      ../src
    ];
  };
  copyBeelding = ''
    cp --recursive --no-preserve=mode ${beelding} beelding
  '';
  dependencies = stdenv.mkDerivation {
    inherit src version;
    pname = "budge-zig-deps";

    nativeBuildInputs = [ zig ];
    dontUseZigBuild = true;
    dontUseZigCheck = true;
    dontUseZigInstall = true;
    dontFixup = true;

    postUnpack = copyBeelding;
    buildPhase = ''
      export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
      ${lib.concatMapStringsSep "\n" (dependency: "zig fetch ${dependency}") extraDependencies}
      zig build --list-steps
    '';
    installPhase = ''
      mv zig-pkg $out
    '';

    outputHash = dependenciesHash;
    outputHashMode = "recursive";
  };
in
stdenv.mkDerivation {
  inherit pname src version;

  zigReleaseMode = "safe";

  nativeBuildInputs = [
    pkg-config
    zig
  ];
  buildInputs = [ sqlite ];
  dontUseZigCheck = true;

  postUnpack = copyBeelding;
  preBuild = ''
    ln --symbolic ${dependencies} zig-pkg
  '';

  meta = {
    description = "Budget by category";
    mainProgram = "budge";
  };
}
