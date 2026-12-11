{ lib, pkgs, ... }:
{
  imports = [
    ../cli/essential.nix
    ../cli/extra.nix
    ../agents
    ./karabiner.nix
    ./paneru.nix
    ./chrome.nix
    ./lan-mouse.nix
    ./hammerspoon.nix
    ./ghostty.nix
    ./omp.nix
  ];

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  xdg.enable = true;

  programs.man.generateCaches = false;

  # ~/.zshrc, ~/.ssh/config and /etc/zshenv are managed by the company's Ansible;
  # don't take them over. Fish (the login shell) imports their environment instead.
  home.sessionPath = [
    "$HOME/.local/bin"
  ];
  programs.fish = {
    plugins = [
      {
        name = "foreign-env";
        src = pkgs.fishPlugins.foreign-env.src;
      }
    ];
    loginShellInit = ''
      for f in /etc/zshenv $HOME/.zshenv $HOME/.zshrc
          test -r $f; and fenv source $f >/dev/null
      end
      # The company Nix (kept for Ansible) wraps itself with NIX_CONFIG settings that the
      # daemon rejects from untrusted users, one warning each; prefer nix-darwin's nix.
      set -l companyNix /nix/var/nix/profiles/default/bin
      set -gx PATH (string match -v -- $companyNix $PATH) $companyNix
    '';
  };

  programs.git.settings.user.email = lib.mkForce "cyrusli@canva.com";

  home.stateVersion = "25.11";
}
