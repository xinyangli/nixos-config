# Ephemeral Linux devbox Home Manager profile.
#
# Pure builds (e.g. `nix build .#homeConfigurations.xin-devbox.activationPackage`)
# default to user "coder" at /home/coder. Real activation uses `--impure` so
# $XIN_FLAKES_HM_USERNAME / $USER and $XIN_FLAKES_HM_HOME / $HOME are picked up.
{
  lib,
  pkgs,
  ...
}:
let
  envUsername = builtins.getEnv "XIN_FLAKES_HM_USERNAME";
  envUser = builtins.getEnv "USER";
  envHome = builtins.getEnv "XIN_FLAKES_HM_HOME";
  envHomeStd = builtins.getEnv "HOME";
  envGitName = builtins.getEnv "DEVBOX_GIT_NAME";
  envGitEmail = builtins.getEnv "DEVBOX_GIT_EMAIL";

  username =
    if envUsername != "" then
      envUsername
    else if envUser != "" then
      envUser
    else
      "coder";

  homeDirectory =
    if envHome != "" then
      envHome
    else if envHomeStd != "" then
      envHomeStd
    else
      "/home/${username}";
in
{
  imports = [
    ./cli/essential.nix
    ./cli/extra.nix
    ./agents
  ];

  home = {
    inherit username homeDirectory;
    stateVersion = "25.11";
    packages = lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      # Lightweight GPU monitor (supports NVIDIA/AMD/Intel)
      pkgs.nvtop
      # Lightweight neovim instead of full nixvim (which pulls in full TeXLive)
      pkgs.neovim
    ];
    sessionVariables = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      # Nix glibc cannot read the host distro's older /usr/lib/locale/locale-archive
      LOCALE_ARCHIVE = "${pkgs.glibcLocalesUtf8}/lib/locale/locale-archive";
    };
  };

  programs.home-manager.enable = true;
  xdg.enable = true;
  programs.man.generateCaches = false;

  # Skip heavy optional packages (nixvim/TeXLive, ffmpeg, coder) so the closure
  # fits comfortably on devboxes with small /nix volumes.
  custom-hm.cli.extra.includeHeavyPackages = false;

  # Prebuilt binaries for llm-agents (omp)
  nix.settings = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };

  # Devboxes run in containers without a systemd user session and rely on
  # forwarded SSH agents; disable user daemons that require systemd or clobber SSH_AUTH_SOCK.
  programs.atuin.daemon.enable = lib.mkForce false;
  services.ssh-agent.enable = lib.mkForce false;

  # Headless SSH environment: avoid pulling GTK3/GNOME and icon themes.
  programs.rbw.settings.pinentry = lib.mkForce pkgs.pinentry-curses;
  catppuccin.gtk.icon.enable = lib.mkForce false;

  # Work standalone from a remote flake (`github:...`) without a local repo checkout.
  custom-hm.omp.mutableConfig = true;
  xdg.configFile."zellij".source = lib.mkForce ../../config/zellij;

  # Auto-allow ~/work projects in direnv without committing machine-specific paths.
  programs.direnv.config.whitelist.prefix = [ "${homeDirectory}/work" ];

  # Preserve machine-specific or corp git identity via env vars or untracked local file.
  programs.git = {
    settings.user = lib.mkMerge [
      (lib.mkIf (envGitName != "") { name = lib.mkForce envGitName; })
      (lib.mkIf (envGitEmail != "") { email = lib.mkForce envGitEmail; })
    ];
    includes = [
      { path = "~/.config/git/config.local"; }
    ];
  };

  # Default login shell on Ubuntu/Linux devboxes is typically bash; manage it so
  # Nix/HM session vars, PATH, and CLI integrations work cleanly on every login
  # while keeping fish ready whenever desired.
  programs.bash = {
    enable = true;
    profileExtra = ''
      # Ensure Nix is on PATH for single-user / rootless installs where /etc/profile.d/nix.sh is absent
      if ! command -v nix >/dev/null 2>&1; then
        for _nix_profile_sh in \
          "/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh" \
          "$HOME/.nix-profile/etc/profile.d/nix.sh" \
          "$HOME/.local/state/nix/profile/etc/profile.d/nix.sh"; do
          if [ -r "$_nix_profile_sh" ]; then
            . "$_nix_profile_sh"
            break
          fi
        done
        unset _nix_profile_sh
      fi

      [ -d "$HOME/bin" ] && PATH="$HOME/bin:$PATH"
      [ -d "$HOME/.local/bin" ] && PATH="$HOME/.local/bin:$PATH"
      export PATH
    '';
    initExtra = ''
      # Devbox / local untracked bash hooks
      [ -r "$HOME/.bash.bashrc" ] && . "$HOME/.bash.bashrc"
      [ -r "$HOME/.config/devbox/bashrc.local" ] && . "$HOME/.config/devbox/bashrc.local"
    '';
  };

  programs.fish.interactiveShellInit = lib.mkAfter ''
    if test -r "$HOME/.config/devbox/config.local.fish"
      source "$HOME/.config/devbox/config.local.fish"
    end
  '';
}
