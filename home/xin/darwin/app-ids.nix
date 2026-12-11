# Bundle identifiers shared by the Karabiner (physical keyboard) and Hammerspoon
# (lan-mouse input) keymaps, so both treat the same apps specially.
{
  terminals = [
    "com.superlogical.rex"
    "com.apple.Terminal"
    "com.googlecode.iterm2"
    "com.mitchellh.ghostty"
    "com.github.wez.wezterm"
    "net.kovidgoyal.kitty"
    "org.alacritty"
  ];

  # Remote desktops and VMs; together with terminals, Ctrl must reach them untouched
  vms = [
    "com.utmapp.UTM"
    "com.microsoft.rdc.macos"
    "com.vmware.fusion"
    "com.parallels.desktop.console"
  ];

  browsers = [
    "com.google.Chrome"
    "org.mozilla.firefox"
    "com.apple.Safari"
  ];
}
