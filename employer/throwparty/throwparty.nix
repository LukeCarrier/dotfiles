{
  config,
  inputs,
  pkgs,
  ...
}:
{
  imports = [ inputs.throwparty.homeManagerModules.subtunnel ];

  programs.subtunnel = {
    enable = true;
    package = inputs.throwparty.packages.${pkgs.stdenv.hostPlatform.system}.subtunnel;
    server = "subtunnel.throwparty.net:8443";
    tokenFile = config.sops.secrets.subtunnel-token.path;
  };

  home.packages = with pkgs; [
    github-cli-tools
  ];

  sops.secrets = {
    subtunnel-token = {
      format = "yaml";
      key = "subtunnel/token";
    };
    npmrc = {
      format = "yaml";
      key = "npm/rc";
      path = "${config.home.homeDirectory}/.npmrc";
    };
    yarnrc = {
      format = "yaml";
      key = "yarn/rc";
      path = "${config.home.homeDirectory}/.yarnrc.yml";
    };
  };

  programs.firefox.profiles.default.search.engines."throwparty/Go" = {
    definedAliases = [ "go" ];
    urls = [
      { template = "https://go.throw.party/{searchTerms}"; }
    ];
  };
}
