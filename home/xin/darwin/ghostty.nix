# Ghostty: the closest macOS counterpart of foot (fast, minimal, plain-text config).
# Font and size follow foot and fontconfig's monospace list on Linux; colours come from
# the shared catppuccin module.
# Ctrl+Shift+C/V copy/paste comes from Karabiner's terminal rule (app-ids.nix).
{ pkgs, ... }:
{
  # JetBrains Mono and Nerd Font symbols are built into Ghostty
  home.packages = [ pkgs.source-han-mono ];

  programs.ghostty = {
    enable = true;
    # The source-built `ghostty` is Linux-only; this is the upstream signed app
    package = pkgs.ghostty-bin;
    settings = {
      font-family = [
        "JetBrains Mono"
        "Source Han Mono SC"
      ];
      font-size = 14;
      # Like foot under niri: no title bar, Paneru does the window management
      macos-titlebar-style = "hidden";
      # Alt+B/F/. etc. reach the shell as Meta, as on Linux
      macos-option-as-alt = true;
      mouse-hide-while-typing = true;
      window-save-state = "never";
    };
  };
}
