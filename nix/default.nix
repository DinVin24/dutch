{ pkgs ? import (import ./nixpkgs.nix) { } }:
{
  server = pkgs.callPackage ./package.nix { };
  godot = pkgs.callPackage ./godot.nix { };
}
