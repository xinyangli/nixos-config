{
  inputs = {
    # Pin nixpkgs to a specific commit
    nixpkgs.url = "github:xinyangli/nixpkgs/deploy";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-24.11";

    simple-nixos-mailserver.url = "gitlab:simple-nixos-mailserver/nixos-mailserver/main";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    paneru = {
      url = "github:karinushka/paneru";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nur = {
      url = "github:nix-community/NUR";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    run0-sudo-shim = {
      url = "github:lordgrimmauld/run0-sudo-shim";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    flake-utils = {
      url = "github:numtide/flake-utils";
    };

    colmena = {
      url = "github:zhaofengli/colmena";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:Mic92/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    my-nixvim = {
      url = "git+https://git.xiny.li/xin/nixvim";
    };

    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    comin = {
      url = "github:xinyangli/comin/garnix-executor";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Home Manager module for comin, only available on this sibling branch.
    # TODO: merge into the garnix-executor branch to collapse the two inputs.
    comin-hm = {
      url = "github:xinyangli/comin/home-manager-support";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    nixos-sbc = {
      url = "github:nakato/nixos-sbc/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote/master";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "rust-overlay";
    };

    vicinae = {
      url = "github:vicinaehq/vicinae";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    chinese-fonts-overlay = {
      url = "github:brsvh/chinese-fonts-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ranet-ipsec = {
      url = "github:NickCao/ranet";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };

    strongswan-kernel-rust = {
      url = "github:NickCao/strongswan-kernel-rust";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
    };

    miniflux-tts = {
      url = "git+https://github.com/xinyangli/miniflux-tts";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dnsmasq-china-list = {
      url = "github:felixonmars/dnsmasq-china-list";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      nix-darwin,
      paneru,
      nixos-hardware,
      sops-nix,
      run0-sudo-shim,
      flake-utils,
      nur,
      catppuccin,
      my-nixvim,
      nix-vscode-extensions,
      colmena,
      simple-nixos-mailserver,
      nix-index-database,
      disko,
      comin,
      comin-hm,
      nixos-sbc,
      lanzaboote,
      vicinae,
      chinese-fonts-overlay,
      ranet-ipsec,
      strongswan-kernel-rust,
      llm-agents,
      miniflux-tts,
      dnsmasq-china-list,
      ...
    }:
    let
      # Convert dnsmasq-china-list (server=/domain/ip) to one domain per line for knot-resolver
      chinaDomainsText =
        let
          extractDomains =
            content:
            nixpkgs.lib.pipe content [
              (nixpkgs.lib.splitString "\n")
              (map (line: builtins.match "server=/([^/]+)/.*" (nixpkgs.lib.strings.trim line)))
              (nixpkgs.lib.filter (m: m != null))
              (map (m: builtins.elemAt m 0))
            ];
          listFiles = [
            "accelerated-domains.china.conf"
            "apple.china.conf"
            "google.china.conf"
          ];
        in
        nixpkgs.lib.concatStringsSep "\n" (
          nixpkgs.lib.concatMap (f: extractDomains (builtins.readFile "${dnsmasq-china-list}/${f}")) listFiles
          ++ [
            "test.steampowered.com"
            "steamserver.net"
            "api.steampowered.com"
          ]
        );

      mkPkgs =
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [
            ranet-ipsec.overlays.default
            (import ./overlays/add-pkgs.nix)
          ];
        };

      testJobs =
        system:
        let
          pkgs = mkPkgs system;
        in
        {
          backup-test = pkgs.testers.nixosTest (import ./tests/backup.nix);
          ipsec-mesh-test = pkgs.testers.nixosTest (
            args: import ./tests/ipsec-mesh (args // { inherit strongswan-kernel-rust; })
          );
          # mesh-sshd-test = pkgs.testers.nixosTest (import ./tests/mesh-sshd);
          # mesh-caddy-test = pkgs.testers.nixosTest (import ./tests/mesh-caddy);
          # mesh-gost-test = pkgs.testers.nixosTest (import ./tests/mesh-gost);
          # kresd-localdns-test = pkgs.testers.nixosTest (
          #   import ./tests/kresd-localdns.nix { inherit chinaDomainsText; }
          # );
          kanidm-provision-test = pkgs.testers.nixosTest (import ./tests/kanidm-provision);
          # pam-oath-test = pkgs.testers.nixosTest (
          #   import ./tests/pam-oath.nix {
          #     inherit pkgs;
          #     run0SudoShimModule = run0-sudo-shim.nixosModules.default;
          #   }
          # );
        };

      editorOverlay = (
        final: prev: {
          inherit (nix-vscode-extensions.extensions.${prev.stdenv.hostPlatform.system}) vscode-marketplace;
          inherit (self.packages.${prev.stdenv.hostPlatform.system}) nixvim;
        }
      );
      mylibModule = {
        options.my-lib = nixpkgs.lib.mkOption {
          type = nixpkgs.lib.types.attrs;
          default = import ./overlays/my-lib { lib = nixpkgs.lib; };
        };
      };
      overlayModule = {
        config = {
          nixpkgs.overlays = [
            editorOverlay
            llm-agents.overlays.shared-nixpkgs
            chinese-fonts-overlay.overlays.default
            ranet-ipsec.overlays.default
            (import ./overlays/add-pkgs.nix)
            (_: prev: { miniflux-tts = miniflux-tts.packages.${prev.stdenv.hostPlatform.system}.default; })
          ];
        };
      };
      deploymentModule = {
        deployment.targetUser = "xin";
      };
      cominHmModule = import ./modules/home-manager/comin.nix { comin = comin-hm; };
      sharedHmModules = [
        mylibModule
        self.homeManagerModules.default
        cominHmModule
        sops-nix.homeManagerModules.sops
        nix-index-database.homeModules.nix-index
        catppuccin.homeModules.catppuccin
        vicinae.homeManagerModules.default
      ];
      sharedNixosModules = [
        self.nixosModules.default
        sops-nix.nixosModules.sops
        comin.nixosModules.comin
        run0-sudo-shim.nixosModules.default
      ];
      nodeNixosModules = {
        weilite = [
          ./machines/weilite
        ];
        agate = [
          disko.nixosModules.disko
          ./machines/agate
        ];
        hafnon = [
          disko.nixosModules.disko
          ./machines/hafnon
        ];
        cinnabar = [
          disko.nixosModules.disko
          catppuccin.nixosModules.catppuccin
          lanzaboote.nixosModules.lanzaboote
          machines/cinnabar/configuration.nix
          # (mkHome "xin" "cinnabar")
        ];
        la-00 = [
          disko.nixosModules.disko
          ./machines/dolomite/bandwagon.nix
          ./machines/dolomite/common.nix
        ];
        fra-00 = [
          disko.nixosModules.disko
          ./machines/dolomite/fra.nix
          ./machines/dolomite/common.nix
        ];
        osmium = [
          ./machines/osmium
        ];
        thorite = [
          disko.nixosModules.disko
          ./machines/thorite
        ];
        biotite = [
          disko.nixosModules.disko
          simple-nixos-mailserver.nixosModules.default
          ./machines/biotite
        ];
        baryte = [
          nixos-sbc.nixosModules.default
          nixos-sbc.nixosModules.boards.bananapi.bpir4
          ./machines/baryte
        ];
      };
      sharedColmenaModules = [
        deploymentModule
      ]
      ++ sharedNixosModules;
      mkHome =
        user: host:
        { ... }:
        {
          imports = [ home-manager.nixosModules.home-manager ];
          config = {
            home-manager = {
              sharedModules = sharedHmModules;
              useGlobalPkgs = true;
              useUserPackages = true;
            };
            home-manager.users.${user} = (import ./home).${user}.${host};
          };
        };
      mkNixos =
        {
          hostname,
          modules ? [ ],
        }:
        nixpkgs.lib.nixosSystem {
          modules =
            sharedNixosModules
            ++ nodeNixosModules.${hostname}
            ++ [
              (
                { lib, ... }:
                {
                  networking.hostName = lib.mkDefault hostname;
                }
              )
            ]
            ++ modules;
        };
      mkDarwin =
        {
          hostname,
          user,
          modules ? [ ],
        }:
        nix-darwin.lib.darwinSystem {
          modules = [
            mylibModule
            overlayModule
            ./machines/${hostname}
            home-manager.darwinModules.home-manager
            {
              home-manager = {
                sharedModules = sharedHmModules ++ [ paneru.homeModules.paneru ];
                useGlobalPkgs = true;
                useUserPackages = true;
                users.${user} = ./home/xin/darwin;
              };
            }
          ]
          ++ modules;
        };
      # TODO:
      mkColmenaHive =
        {
          hostname,
        }:
        colmena.lib.makeHive {
          meta = {
            # FIXME:
            nixpkgs = import nixpkgs { system = "x86_64-linux"; };
          };
        };
    in
    {
      nixosModules.default = {
        imports = [
          ./modules/nixos
          strongswan-kernel-rust.nixosModules.default
          mylibModule
          overlayModule
          {
            _module.args = {
              inherit chinaDomainsText;
            };
          }
        ];
      };
      homeManagerModules.default = import ./modules/home-manager;

      colmenaHive = colmena.lib.makeHive {
        meta = {
          # FIXME:
          nixpkgs = import nixpkgs {
            system = "x86_64-linux";
          };
        };

        la-00 =
          { ... }:
          {
            imports = nodeNixosModules.la-00 ++ sharedColmenaModules;
            nixpkgs.system = "x86_64-linux";
            networking.hostName = "la-00";
            system.stateVersion = "21.05";
            deployment = {
              targetHost = "la-00.video.10118244.xyz";
              buildOnTarget = false;
              tags = [ "proxy" ];
            };
          };

        fra-00 =
          { ... }:
          {
            imports = nodeNixosModules.fra-00 ++ sharedColmenaModules;
            nixpkgs.system = "x86_64-linux";
            networking.hostName = "fra-00";
            system.stateVersion = "24.05";
            deployment = {
              targetHost = "fra-00.video.10118244.xyz";
              buildOnTarget = false;
              tags = [ "proxy" ];
            };
          };

        raspite =
          { ... }:
          {
            deployment = {
              targetHost = "raspite.coho-tet.ts.net";
              buildOnTarget = false;
            };
            nixpkgs.system = "aarch64-linux";
            imports = [
              "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
              nixos-hardware.nixosModules.raspberry-pi-4
              machines/raspite/configuration.nix
            ]
            ++ sharedColmenaModules;
          };

        thorite =
          { ... }:
          {
            imports = nodeNixosModules.thorite ++ sharedColmenaModules;
            deployment = {
              buildOnTarget = false;
            };
          };
        biotite =
          { ... }:
          {
            imports = nodeNixosModules.biotite ++ sharedColmenaModules;
          };

        osmium =
          { ... }:
          {
            deployment = {
              targetHost = "osmium.coho-tet.ts.net";
              buildOnTarget = false;
            };
            imports = nodeNixosModules.osmium ++ sharedColmenaModules;
          };
      };

      homeConfigurations =
        let
          idmUsername = "xin@auth.xiny.li";
          idmHmModule = {
            home = {
              stateVersion = "25.11";
              homeDirectory = nixpkgs.lib.mkDefault "/home/${idmUsername}";
              username = nixpkgs.lib.mkDefault idmUsername;
            };
          };
        in
        {
          "xin-x86_64-linux" = home-manager.lib.homeManagerConfiguration {
            pkgs = import nixpkgs {
              system = "x86_64-linux";
              config = {
                allowUnfree = true;
              };
            };
            modules = [
              ./home/xin/full.nix
              ./modules/home-manager
              idmHmModule
              overlayModule
              {
                commonSettings.comin = {
                  enable = true;
                  configuration = "xin-x86_64-linux";
                };
              }
            ]
            ++ sharedHmModules;
          };
          "xin-x86_64-minimal-cli" = home-manager.lib.homeManagerConfiguration {
            pkgs = import nixpkgs {
              system = "x86_64-linux";
            };
            modules = [
              ./home/xin/minimal-cli.nix
              ./modules/home-manager
              idmHmModule
              overlayModule
            ]
            ++ sharedHmModules;
          };
          "xin-x86_64-full-cli" = home-manager.lib.homeManagerConfiguration {
            pkgs = import nixpkgs {
              system = "x86_64-linux";
            };
            modules = [
              ./home/xin/full-cli.nix
              ./modules/home-manager
              idmHmModule
              overlayModule
            ]
            ++ sharedHmModules;
          };
          "xin-x86_64-vibe-coding" = home-manager.lib.homeManagerConfiguration {
            pkgs = import nixpkgs {
              system = "x86_64-linux";
            };
            modules = [
              ./home/xin/full-cli.nix
              ./modules/home-manager
              idmHmModule
              overlayModule
              {
                commonSettings.comin = {
                  enable = true;
                  configuration = "xin-x86_64-vibe-coding";
                };
              }
            ]
            ++ sharedHmModules;
          };
          "xin-devbox" = home-manager.lib.homeManagerConfiguration {
            pkgs = import nixpkgs {
              system = "x86_64-linux";
              config = {
                allowUnfree = true;
              };
            };
            modules = [
              ./home/xin/devbox.nix
              ./modules/home-manager
              overlayModule
              {
                # Use llm-agents' own package output so omp hits cache.numtide.com directly
                custom-hm.omp.package = llm-agents.packages.x86_64-linux.omp;
              }
            ]
            ++ sharedHmModules;
          };
        };

      darwinConfigurations = {
        canva-mbp = mkDarwin {
          hostname = "canva-mbp";
          user = "cyrusli";
        };
      };

      nixosConfigurations = {
        cinnabar = mkNixos {
          hostname = "cinnabar";
        };

        weilite = mkNixos {
          hostname = "weilite";
        };

        agate = mkNixos {
          hostname = "agate";
        };

        hafnon = mkNixos {
          hostname = "hafnon";
        };

        baryte = mkNixos {
          hostname = "baryte";
        };
      }
      // self.colmenaHive.nodes;

      hydraJobs =
        let
          includeHosts = [
            "agate"
            # "raspite"
            # "baryte"
            # "osmium"
            "hafnon"
            "thorite"
            "biotite"
            "la-00"
            "fra-00"
          ];

          nixosConfigurationJobs = builtins.listToAttrs (
            map (h: {
              name = h;
              value = self.nixosConfigurations.${h}.config.system.build.toplevel;
            }) includeHosts
          );

          includeHomes = [
            "xin-x86_64-linux"
            "xin-x86_64-minimal-cli"
            "xin-x86_64-full-cli"
            "xin-x86_64-vibe-coding"
            "xin-devbox"
          ];

          homeConfigurationJobs = builtins.listToAttrs (
            map (h: {
              name = "home-${h}";
              value = self.homeConfigurations.${h}.activationPackage;
            }) includeHomes
          );
        in
        nixosConfigurationJobs // homeConfigurationJobs;
      # // {
      #   # Exposed as Hydra jobs in addition to the per-system checks.
      #   tests = nixpkgs.lib.genAttrs [
      #     "aarch64-linux"
      #   ] testJobs;
      # };
    }
    // flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = mkPkgs system;

        mkHomeConfiguration = user: host: {
          name = "${user}-${host}";
          value = home-manager.lib.homeManagerConfiguration {
            inherit pkgs;
            modules = [
              (import ./home).${user}.${host}
              overlayModule
            ]
            ++ sharedHmModules;
          };
        };

        python3WithTools = pkgs.python3.withPackages (
          ps: with ps; [
            requests
            grafana-client
          ]
        );
      in
      {
        checks = testJobs system;

        devShells = {
          default = pkgs.mkShell {
            packages =
              with pkgs;
              [
                colmena.packages.${system}.colmena
                nix
                git
                sops
                nix-output-monitor
                nil
                nvd
                nh
                python3WithTools
                nixd
              ]
              # Secure Boot keys, for the NixOS machines
              ++ lib.optionals stdenv.hostPlatform.isLinux [ sbctl ];
          };
        };

        packages = {
          nixvim = my-nixvim.packages.${system}.default;
        };
      }
    );
}
