# Paneru: niri-style scrollable tiling on macOS.
# Bindings mirror config/niri/config.kdl with the physical (left) Cmd key as Mod.
# Karabiner emits right Cmd for its Ctrl->Cmd remaps, so `lcmd` here never fires
# from an app shortcut like Ctrl+L.
#
# After every rebuild that changes the binary, re-grant Accessibility permission
# (System Settings -> Privacy & Security -> Accessibility), then
# `launchctl kickstart -k gui/$(id -u)/com.github.karinushka.paneru`.
{ lib, options, ... }:
let
  mod = "lcmd";
  bind = mods: key: lib.concatStringsSep " + " ([ mod ] ++ mods) + " - " + key;

  workspaceBindings = lib.listToAttrs (
    lib.concatMap (
      n:
      let
        i = toString n;
      in
      [
        (lib.nameValuePair "window_virtualnum_${i}" (bind [ ] i))
        (lib.nameValuePair "window_virtualmovenum_${i}" (bind [ "ctrl" ] i))
      ]
    ) (lib.range 1 9)
  );
in
{
  services.paneru = {
    enable = true;
    # lan-mouse sends modifiers without a left/right flag, which Paneru's keyboard
    # matcher ignores, so `lcmd` bindings never fired from the Linux keyboard.
    # Paneru's tap is at the HID level, so this cannot be fixed in Hammerspoon.
    package = options.services.paneru.package.default.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/paneru-sideless-modifiers.patch ];
    });
    luaConfig.enable = false;
    settings = {
      options = {
        focus_follows_mouse = false;
        mouse_follows_focus = false;
        preset_column_widths = [
          0.33333
          0.5
          0.66667
        ];
        window_resize_step = 0.1;
        # Like niri: moving past the last workspace opens a fresh one, and empty ones go away
        create_virtual_workspace_automatically = true;
        reap_empty_workspaces = true;
        # No animations (animation_speed left unset): every frame moves windows through the
        # Accessibility API, and slow apps (Chromium/Electron) visibly lag behind.
        virtual_workspace_animations = false;
      };
      swipe.scroll = {
        modifier = mod;
        window_step = true;
      };
      bindings = {
        window_focus_west = bind [ ] "h";
        window_focus_east = bind [ ] "l";
        window_virtualfocus_south = bind [ ] "j";
        window_virtualfocus_north = bind [ ] "k";

        window_swap_west = bind [ "ctrl" ] "h";
        window_swap_east = bind [ "ctrl" ] "l";
        window_virtualmove_south = [
          (bind [ "ctrl" ] "j")
          (bind [ "ctrl" ] "n")
        ];
        window_virtualmove_north = [
          (bind [ "ctrl" ] "k")
          (bind [ "ctrl" ] "u")
        ];

        window_focus_first = bind [ ] "home";
        window_focus_last = bind [ ] "end";
        window_swap_first = bind [ "ctrl" ] "home";
        window_swap_last = bind [ "ctrl" ] "end";

        window_nextdisplay = [
          (bind [ "shift" "ctrl" ] "h")
          (bind [ "shift" "ctrl" ] "l")
        ];

        window_virtual_south = [
          (bind [ ] "n")
          (bind [ ] "pagedown")
        ];
        window_virtual_north = [
          (bind [ ] "u")
          (bind [ ] "pageup")
        ];

        window_consume = [
          (bind [ ] "comma")
          (bind [ ] "i")
        ];
        window_expel = [
          (bind [ ] "period")
          (bind [ ] "o")
        ];
        window_stack = bind [ ] "leftbracket";
        window_unstack = bind [ ] "rightbracket";

        window_resize = bind [ ] "r";
        window_vertical_resize = bind [ "shift" ] "r";
        window_equalize = bind [ "ctrl" ] "r";
        window_fullwidth = bind [ ] "f";
        window_center = bind [ ] "c";
        window_step_shrink = bind [ ] "minus";
        window_step_grow = bind [ ] "equal";
        window_vertical_step_shrink = bind [ "shift" ] "minus";
        window_vertical_step_grow = bind [ "shift" ] "equal";

        window_manage = bind [ ] "v";
        window_tabbeddisplay = bind [ ] "w";

        quit = bind [ "shift" ] "e";
      }
      // workspaceBindings;
    };
  };
}
