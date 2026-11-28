nix := 'nix --extra-experimental-features "nix-command flakes"'

default:
    @just --list

# Update flake.lock: every input, or only the ones named (e.g. `just update nixpkgs-unstable`)
update *inputs:
    {{nix}} flake update --flake {{justfile_directory()}} {{inputs}}
