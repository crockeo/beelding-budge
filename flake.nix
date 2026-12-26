{
  inputs = {
    beelding = {
      url = "github:crockeo/beelding";
      flake = false;
    };
    flake-utils.url = "github:numtide/flake-utils";
    nixpkgs.url = "nixpkgs/nixos-26.11";
    zig-flake = {
      url = "github:silversquirl/zig-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zls = {
      url = "github:zigtools/zls/0.17.1";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        zig-flake.follows = "zig-flake";
      };
    };
  };

  outputs = { self, beelding, flake-utils, nixpkgs, zig-flake, zls }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        zig = zig-flake.packages.${system}.zig_0_17_1;
        runtimeLibraries = pkgs.lib.optionals pkgs.stdenv.isLinux [
          pkgs.libGL
          pkgs.libxkbcommon
          pkgs.wayland
        ];
      in
        {
          devShells.default = pkgs.mkShell {
            packages = [
              pkgs.just
              pkgs.ripgrep
              pkgs.sqlite
              pkgs.watchexec
              zig
              zls.packages.${system}.zls
            ];
            LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath runtimeLibraries;
          };

          packages = {
            default =
              if pkgs.stdenv.hostPlatform.isDarwin
              then pkgs.callPackage ./nix/darwin.nix { inherit beelding zig; }
              else pkgs.callPackage ./nix/linux.nix { inherit beelding runtimeLibraries zig; };
          };
        });
}
