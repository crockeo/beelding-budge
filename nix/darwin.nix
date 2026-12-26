{
  lib,
  stdenv,
  beelding,
  callPackage,
  libicns,
  librsvg,
  rcodesign,
  sqlite,
  writeText,
  zig,
  zlib,
}:

let
  core = callPackage ./core.nix {
    inherit beelding zig;
    dependenciesHash = "sha256-+7iS2Q0PWlhPH5exsur5EC6LSJ1zkB8gdSKc4rAu6Ls=";
  };
  infoPlist = writeText "Info.plist" (lib.generators.toPlist { escape = true; } {
    CFBundleDevelopmentRegion = "en";
    CFBundleDisplayName = "Budge";
    CFBundleExecutable = "budge";
    CFBundleIconFile = "budge";
    CFBundleIdentifier = "net.crockeo.budge";
    CFBundleInfoDictionaryVersion = "6.0";
    CFBundleName = "Budge";
    CFBundlePackageType = "APPL";
    CFBundleShortVersionString = core.version;
    CFBundleVersion = core.version;
    LSApplicationCategoryType = "public.app-category.finance";
    LSMinimumSystemVersion = stdenv.hostPlatform.darwinMinVersion;
    NSHighResolutionCapable = true;
  });
  sqliteLibrary = "${lib.getLib sqlite}/lib/libsqlite3.dylib";
in
stdenv.mkDerivation {
  pname = "budge";
  inherit (core) version;

  dontUnpack = true;

  nativeBuildInputs = [
    libicns
    librsvg
    rcodesign
  ];

  installPhase = ''
    runHook preInstall

    contents=$out/Applications/Budge.app/Contents
    install -D --mode=755 ${core}/bin/budge $contents/MacOS/budge
    install -D --mode=644 ${sqliteLibrary} $contents/Frameworks/libsqlite3.dylib
    install -D --mode=644 ${infoPlist} $contents/Info.plist

    for size in 16 32 128 256 512 1024; do
      rsvg-convert --width=$size --height=$size --output=icon-$size.png ${../src/assets/icons/budge.svg}
    done
    mkdir $contents/Resources
    png2icns $contents/Resources/budge.icns icon-*.png

    install -D --mode=755 ${core}/bin/budge-import $out/bin/budge-import
    ln --symbolic $contents/MacOS/budge $out/bin/budge

    runHook postInstall
  '';
  postFixup = ''
    install_name_tool -id @rpath/libsqlite3.dylib $contents/Frameworks/libsqlite3.dylib
    install_name_tool -change ${lib.getLib zlib}/lib/libz.dylib /usr/lib/libz.1.dylib $contents/Frameworks/libsqlite3.dylib
    install_name_tool -change ${sqliteLibrary} @executable_path/../Frameworks/libsqlite3.dylib $contents/MacOS/budge
    rcodesign sign $out/Applications/Budge.app
  '';

  meta = {
    inherit (core.meta) description mainProgram;
    platforms = lib.platforms.darwin;
  };
}
