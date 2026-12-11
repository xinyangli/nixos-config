# lan-mouse: receive keyboard/mouse from the Linux machine (niri has no InputCapture
# portal for Deskflow, but supports what lan-mouse needs).
#
# ~/.config/lan-mouse/config.toml is left mutable on purpose: authorizing a peer's
# certificate fingerprint writes it back, e.g.
#   lan-mouse cli authorize-key <name> <fingerprint> && lan-mouse cli save-config
#
# After each update of the binary, re-grant Accessibility to .lan-mouse-wrapped and
# allow incoming connections when the (company-managed) firewall asks.
{ pkgs, ... }:
{
  home.packages = [ pkgs.lan-mouse ];

  launchd.agents.lan-mouse = {
    enable = true;
    config = {
      ProgramArguments = [
        "${pkgs.lan-mouse}/bin/lan-mouse"
        # Receive only. The macOS capture backend grabs the pointer at screen edges
        # even with no client there, which kept the cursor boxed in on the
        # OpenDisplay screen.
        "--capture-backend"
        "dummy"
        "daemon"
      ];
      RunAtLoad = true;
      KeepAlive = true;
      ProcessType = "Interactive";
      StandardOutPath = "/tmp/lan-mouse.log";
      StandardErrorPath = "/tmp/lan-mouse.log";
    };
  };
}
