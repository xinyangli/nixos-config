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
  package = cfg.package;
  omp = lib.getExe' package "omp";
in
{
  options.custom-hm.omp = {
    enable = lib.mkEnableOption "omp";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.llm-agents.omp;
      description = "The omp package to install.";
    };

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

    mutableConfig = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Seed ~/.omp/agent/config.yml as a writable copy and link skills from the flake store instead of out-of-store symlinks.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Under a NixOS/nix-darwin host with useGlobalPkgs, nixpkgs is configured system-wide
    nixpkgs.config = lib.mkIf (!(osConfig.home-manager.useGlobalPkgs or false)) {
      allowUnfree = true;
    };

    home.packages = [ package ];

    home.file =
      if cfg.mutableConfig then
        {
          ".omp/agent/skills".source = ../../config/omp/skills;
        }
      else
        {
          ".omp/agent/config.yml".source = config.lib.file.mkOutOfStoreSymlink "${configDir}/config.yml";
          ".omp/agent/skills".source = config.lib.file.mkOutOfStoreSymlink "${configDir}/skills";
        };

    home.activation.seedOmpConfig = lib.mkIf cfg.mutableConfig (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        cfg_file="$HOME/.omp/agent/config.yml"
        if [[ -L "$cfg_file" && ! -e "$cfg_file" ]]; then
          run rm -f "$cfg_file"
        fi
        if [[ ! -e "$cfg_file" ]]; then
          run install -Dm 0644 ${../../config/omp/config.yml} "$cfg_file"
        fi
      ''
    );

    home.activation.installOmpExtensions = lib.mkIf (cfg.extensions != [ ]) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        ${lib.optionalString (lib.elem "herdr" cfg.extensions) ''
          run mkdir -p "$HOME/.omp/agent/extensions"
          run ${pkgs.herdr}/bin/herdr integration install omp
        ''}
      ''
    );

    home.activation.installOmpPlugins = lib.mkIf (cfg.plugins != [ ]) (
      lib.hm.dag.entryAfter [ "writeBoundary" "seedOmpConfig" ] ''
        for plugin in ${lib.escapeShellArgs cfg.plugins}; do
          if [[ ! -d "$HOME/.omp/plugins/node_modules/$plugin" ]]; then
            run ${omp} plugin install "$plugin" </dev/null
          fi
        done
      ''
    );
  };
}
