{ config, lib, pkgs, ... }:
let
  inherit (config.sops) templates;
in
{
  nix.package = lib.mkDefault pkgs.nix;

  sops.secrets.nix-github = {
    format = "yaml";
    key = "nix/github";
  };

  sops.templates."nix-access-tokens".content = ''
    access-tokens = github.com=${config.sops.placeholder.nix-github}
  '';

  sops.templates."nix-netrc".content = ''
    machine github.com
    login api
    password ${config.sops.placeholder.nix-github}
    machine codeload.github.com
    login api
    password ${config.sops.placeholder.nix-github}
  '';

  # Flake input resolution runs in the nix client, not the daemon, so the
  # root-only files under /run/secrets/rendered are unreadable here and Nix
  # silently drops the include, leaving every github: input unauthenticated.
  nix.extraOptions = ''
    !include ${templates."nix-access-tokens".path}
    netrc-file = ${templates."nix-netrc".path}
  '';
}
