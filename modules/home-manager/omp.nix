{
  config,
  lib,
  pkgs,
  osConfig ? null,
  ...
}:
let
  cfg = config.custom-hm.omp;
  configDir = "${config.my-lib.flakePath config}/config/omp";
  package = pkgs.llm-agents.omp;
  omp = lib.getExe' package "omp";
in
{
  options.custom-hm.omp = {
    enable = lib.mkEnableOption "omp";

    extensions = lib.mkOption {
      type = lib.types.listOf (
        lib.types.enum [
          "herdr"
        ]
      );
      default = [ ];
      example = [ "herdr" ];
      description = "Extensions to install for omp.";
    };

    plugins = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "pi-simplify" ];
      description = "npm packages installed with `omp plugin install` when missing.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Under a NixOS/nix-darwin host with useGlobalPkgs, nixpkgs is configured system-wide
    nixpkgs.config = lib.mkIf (!(osConfig.home-manager.useGlobalPkgs or false)) {
      allowUnfree = true;
    };

    home.packages = [ package ];

    home.file = {
      ".omp/agent/config.yml".source = config.lib.file.mkOutOfStoreSymlink "${configDir}/config.yml";
      ".omp/agent/skills".source = config.lib.file.mkOutOfStoreSymlink "${configDir}/skills";
    };

    home.activation.installOmpExtensions = lib.mkIf (cfg.extensions != [ ]) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        ${lib.optionalString (lib.elem "herdr" cfg.extensions) ''
          run ${pkgs.herdr}/bin/herdr integration install omp
        ''}
      ''
    );

    home.activation.installOmpPlugins = lib.mkIf (cfg.plugins != [ ]) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        for plugin in ${lib.escapeShellArgs cfg.plugins}; do
          if [[ ! -d "$HOME/.omp/plugins/node_modules/$plugin" ]]; then
            run ${omp} plugin install "$plugin" </dev/null
          fi
        done
      ''
    );
  };
}
