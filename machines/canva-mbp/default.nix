{ config, pkgs, ... }:
let
  user = "cyrusli";
in
{
  nixpkgs.hostPlatform = "aarch64-darwin";
  nixpkgs.config.allowUnfree = true;

  # Split ownership with the company's Ansible (canva.devenv.nix role):
  # - Ansible owns /nix/var/nix/profiles/default (patched Nix 2.19 client). It only checks
  #   that binary's version, so leave it alone or it reinstalls the patched Nix there.
  # - nix-darwin owns the daemon and /etc/nix/nix.conf with a current Nix, which the
  #   patched 2.19 daemon blocked (e.g. it rejects store paths starting with ".").
  # Setting nix.enable = false again restores the company's daemon on activation.
  nix = {
    enable = true;
    package = pkgs.nixVersions.latest;
    settings = {
      # Ansible's lineinfile expects exactly this line, so it leaves the file alone
      ssl-cert-file = "/etc/ssl/cert.pem";
      experimental-features = [
        "nix-command"
        "flakes"
        "recursive-nix"
      ];
      extra-substituters = [
        # Internal cache, unsigned (reachable over WARP)
        "https://nix.cache.canva-internal.com"
        # Prebuilt llm-agents.nix packages
        "https://cache.numtide.com"
      ];
      extra-trusted-public-keys = [
        "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      ];
      # Same as the company's patched Nix: the internal cache serves unsigned paths
      require-sigs = false;
      always-allow-substitutes = true;
    };
  };
  # Build users as created by the company's Nix installer
  ids.gids.nixbld = 30000;

  # Touch ID for sudo, also inside Rex/tmux/zellij sessions (pam_reattach)
  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true;
  };

  # Keep a closed MacBook awake on AC power while OpenDisplay is running (macOS treats
  # OpenDisplay's virtual display as DesktopMode, but brief drops/reconnects flip
  # DesktopMode to 0 and trigger Clamshell Sleep). `disablesleep` has no per-power-source
  # setting, so reconcile on power-source changes and periodically for OpenDisplay
  # start/exit. Removing this leaves the last value in place; undo with
  # `sudo pmset disablesleep 0`.
  launchd.daemons.ac-no-sleep.serviceConfig = {
    ProgramArguments = [
      "/bin/sh"
      "-c"
      ''
        if /usr/bin/pmset -g ps | /usr/bin/grep -q "AC Power" && /usr/bin/pgrep -xq OpenDisplay; then
          want=1
        else
          want=0
        fi
        cur=$(/usr/bin/pmset -g | /usr/bin/awk '/SleepDisabled/ { print $2 }')
        if [ "''${cur:-0}" != "$want" ]; then
          /usr/bin/pmset disablesleep "$want"
        fi
      ''
    ];
    RunAtLoad = true;
    StartInterval = 10;
    ThrottleInterval = 1;
    LaunchEvents."com.apple.notifyd.matching"."com.apple.system.powersources.source".Notification =
      "com.apple.system.powersources.source";
  };

  # Raycast replaces Spotlight on Cmd+Space (hotkeys in system.defaults below); start
  # it at login. Stands in for Raycast's own "Launch at login", which has no setting
  # to manage.
  launchd.user.agents.raycast.serviceConfig = {
    ProgramArguments = [
      "/usr/bin/open"
      "-g"
      "-a"
      "Raycast"
    ];
    RunAtLoad = true;
  };

  system.primaryUser = user;
  users.users.${user} = {
    name = user;
    home = "/Users/${user}";
  };

  # /etc/zshrc, /etc/zshenv and /etc/bashrc carry Ansible/Nix installer blocks,
  # so nix-darwin must not own them.
  programs.zsh.enable = false;
  programs.bash.enable = false;
  programs.fish.enable = true;
  # Lets `chsh` accept fish; the login shell itself is set with chsh, since setting
  # users.users.<name>.shell would require nix-darwin to manage this account.
  environment.shells = [ pkgs.fish ];

  environment.variables = {
    # Includes the corporate CA; matches what the Ansible nix_config sets for zsh
    NIX_SSL_CERT_FILE = "/etc/ssl/cert.pem";
    EDITOR = "vim";
  };

  environment.systemPackages = with pkgs; [
    vim
  ];

  # Karabiner-Elements 15 registers its daemons from /Applications, which the
  # services.karabiner-elements module (written for v14) can't handle. Use the cask.
  homebrew = {
    enable = true;
    onActivation = {
      autoUpdate = false;
      upgrade = false;
      # Homebrew is shared with company-provisioned formulae, never uninstall anything
      cleanup = "none";
    };
    casks = [
      "karabiner-elements"
      "raycast"
      # Use an iPad/iPhone or another Mac as an extra display
      "opendisplay"
      # Rewrites keys injected by lan-mouse, which Karabiner cannot see
      "hammerspoon"
    ];
  };

  system.defaults = {
    dock = {
      autohide = true;
      show-recents = false;
      persistent-apps =
        map (app: "/Applications/${app}.app") [
          "Google Chrome"
          "Slack"
          "zoom.us"
          "Rex"
        ]
        # Installed by home-manager (home/xin/darwin/ghostty.nix)
        ++ (
          let
            hm = config.home-manager.users.${user};
          in
          [ "${hm.home.homeDirectory}/${hm.targets.darwin.copyApps.directory}/Ghostty.app" ]
        );
    };
    NSGlobalDomain = {
      # Linux-like text editing: no auto-correction, key repeat instead of accent popup
      ApplePressAndHoldEnabled = false;
      InitialKeyRepeat = 15;
      KeyRepeat = 2;
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticDashSubstitutionEnabled = false;
      NSAutomaticPeriodSubstitutionEnabled = false;
      NSAutomaticQuoteSubstitutionEnabled = false;
      NSAutomaticSpellingCorrectionEnabled = false;
      # Full keyboard navigation (Tab through all controls)
      AppleKeyboardUIMode = 3;
    };
    CustomUserPreferences = {
      # Shake the mouse to enlarge the pointer (System Settings -> Accessibility ->
      # Display -> Pointer -> Shake mouse pointer to locate). This is the macOS default;
      # pinned so it stays on.
      NSGlobalDomain.CGDisableCursorLocationMagnification = false;
      "com.apple.symbolichotkeys".AppleSymbolicHotKeys = {
        # Cmd+Space / Cmd+Alt+Space open Spotlight; Raycast takes Cmd+Space instead
        "64".enabled = false;
        "65".enabled = false;
        # Ctrl+Left/Right switch Spaces by default; free them for word movement in terminals
        "79".enabled = false;
        "80".enabled = false;
        "81".enabled = false;
        "82".enabled = false;
      };
      "com.raycast.macos".raycastGlobalHotkey = "Command-49";

      # Built-in Pinyin (Simplified) alongside U.S.; Karabiner toggles between them with
      # a lone left Shift. Takes effect after logging out and back in.
      "com.apple.HIToolbox" = {
        AppleEnabledInputSources = [
          {
            InputSourceKind = "Keyboard Layout";
            "KeyboardLayout ID" = 0;
            "KeyboardLayout Name" = "U.S.";
          }
          {
            "Bundle ID" = "com.apple.inputmethod.SCIM";
            InputSourceKind = "Keyboard Input Method";
          }
          {
            "Bundle ID" = "com.apple.inputmethod.SCIM";
            "Input Mode" = "com.apple.inputmethod.SCIM.ITABC";
            InputSourceKind = "Input Mode";
          }
          {
            "Bundle ID" = "com.apple.CharacterPaletteIM";
            InputSourceKind = "Non Keyboard Input Method";
          }
        ];
      };

      # Chrome reads unforced (non-MDM) policies as "recommended": a default the
      # user can still change. 1 = continue where you left off.
      "com.google.Chrome".RestoreOnStartup = 1;
    };
  };

  system.stateVersion = 6;
}
