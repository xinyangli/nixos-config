# Chrome is installed and cloud-managed by the company, so only user preferences are
# touched here. Session restore is set as a policy in machines/canva-mbp.
#
# Vertical tabs have no policy, so flip the profile pref directly. Chrome rewrites
# Preferences on exit, so this only runs while Chrome is closed.
{ lib, pkgs, ... }:
let
  jq = lib.getExe pkgs.jq;
in
{
  home.activation.chromeVerticalTabs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    chromeDir="$HOME/Library/Application Support/Google/Chrome"
    if [[ -d "$chromeDir" ]]; then
      if /usr/bin/pgrep -xq "Google Chrome"; then
        warnEcho "Chrome is running; quit it and switch again to enable vertical tabs"
      else
        for prefs in "$chromeDir"/Default/Preferences "$chromeDir"/Profile\ */Preferences; do
          [[ -f "$prefs" ]] || continue
          if [[ "$(${jq} '.vertical_tabs.enabled // false' "$prefs")" != true ]]; then
            verboseEcho "Enabling vertical tabs in $prefs"
            if [[ ! -v DRY_RUN ]]; then
              ${jq} '.vertical_tabs.enabled = true' "$prefs" > "$prefs.hm-tmp" && mv "$prefs.hm-tmp" "$prefs"
            fi
          fi
        done
      fi
    fi
  '';
}
