{ pkgs ? import <nixpkgs> { } }:
{
  server = pkgs.callPackage ./package.nix { };
  godot = pkgs.callPackage ./godot.nix { };
}
