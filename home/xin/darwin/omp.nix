# omp on the Canva laptop. Models: `/modelpreset switch corp` (config/omp/config.yml).
#
# The omp Chrome extension and its native host, for the browser relay. Registering the
# unpacked extension edits Chrome's profile, which Chrome overwrites while running (see
# chrome.nix). The native host launcher pins the omp store path, so resync it when omp
# changes.
{ lib, pkgs, ... }:
let
  omp = pkgs.llm-agents.omp;
in
{
  home.activation.installOmpChromeRelay = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    relay="$HOME/.omp/browser-relay"
    if [[ -f "$relay/installs.json" ]]; then
      if ! grep -qF ${lib.escapeShellArg "${omp}/"} "$relay/native-host" 2>/dev/null; then
        run ${lib.getExe' omp "omp"} browser-relay sync </dev/null >/dev/null
      fi
    elif /usr/bin/pgrep -xq "Google Chrome"; then
      warnEcho "Chrome is running; quit it and switch again to add the omp extension"
    else
      run ${lib.getExe' omp "omp"} browser-relay install </dev/null
    fi
  '';
}
