# Custom packages. Consumed by flake.nix as `packages.<system>.*`.
# `pkgs` is a nixpkgs instance for the target system.
pkgs:
{
  cliproxyapi = pkgs.callPackage ./cliproxyapi/package.nix { };
  executor = pkgs.callPackage ./executor/package.nix { };
}
