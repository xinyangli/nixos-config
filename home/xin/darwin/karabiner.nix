# Linux-style keybindings on macOS via Karabiner-Elements.
# The app itself is installed by nix-darwin (homebrew cask), this only writes the config.
#
# Summary:
# - Caps Lock is Control everywhere.
# - Outside terminals, Ctrl+<key> acts as Cmd+<key> (copy/paste/undo/save/find/tabs/zoom...),
#   and the PC editing keys work as on Linux (Ctrl+arrows by word, Home/End by line, ...).
# - Inside terminals and VMs Ctrl stays Ctrl; Ctrl+Shift+C/V copy and paste.
#
# Remapped shortcuts are emitted with the *right* Cmd/Option, so they never collide with
# window manager bindings on the physical (left) Cmd key, which plays niri's Mod.
#
# NOTE: karabiner.json is a read-only symlink, edits from the Karabiner GUI will not persist.
{
  lib,
  ...
}:
let
  bundleRegex = id: "^" + lib.escapeRegex id + "$";
  appIds = import ./app-ids.nix;

  terminals = map bundleRegex appIds.terminals;
  # Apps where Ctrl must reach the app untouched
  rawCtrlApps = terminals ++ map bundleRegex appIds.vms;
  browsers = map bundleRegex appIds.browsers;

  unlessApps = ids: [
    {
      type = "frontmost_application_unless";
      bundle_identifiers = ids;
    }
  ];
  ifApps = ids: [
    {
      type = "frontmost_application_if";
      bundle_identifiers = ids;
    }
  ];

  remap =
    {
      from,
      mods ? [ ],
      optional ? [ "shift" ],
      to,
      toMods ? [ ],
      conditions ? unlessApps rawCtrlApps,
    }:
    {
      type = "basic";
      from = {
        key_code = from;
        modifiers = {
          mandatory = mods;
          inherit optional;
        };
      };
      to = [
        {
          key_code = to;
          modifiers = toMods;
        }
      ];
      inherit conditions;
    };

  # Ctrl+<key> -> Cmd+<key>. Deliberately not mapped:
  #   h      (Cmd+H hides the app; Ctrl+H stays backspace in text fields)
  #   y      (redo, special-cased below)
  #   tab, space, grave_accent_and_tilde (already behave the same on macOS)
  ctrlToCmdKeys =
    lib.filter (k: k != "h" && k != "y") (lib.stringToCharacters "abcdefghijklmnopqrstuvwxyz")
    ++ (map toString (lib.range 0 9))
    ++ [
      "hyphen"
      "equal_sign"
      "open_bracket"
      "close_bracket"
      "backslash"
      "semicolon"
      "comma"
      "period"
      "slash"
    ];

  # The built-in Pinyin has no "Shift switches Chinese/English" option, so emulate it
  shiftTogglesInputSource =
    let
      toggle = targetId: conditionType: {
        type = "basic";
        from.key_code = "left_shift";
        to = [
          {
            key_code = "left_shift";
            lazy = true;
          }
        ];
        to_if_alone = [ { select_input_source.input_source_id = targetId; } ];
        conditions = [
          {
            type = conditionType;
            input_sources = [ { language = "^en$"; } ];
          }
        ];
      };
    in
    {
      description = "Lone left Shift toggles U.S. / Pinyin";
      manipulators = [
        (toggle "^com\\.apple\\.inputmethod\\.SCIM\\.ITABC$" "input_source_if")
        (toggle "^com\\.apple\\.keylayout\\.US$" "input_source_unless")
      ];
    };

  rules = [
    shiftTogglesInputSource
    {
      description = "PC editing keys: Ctrl+arrows/backspace by word, Home/End by line";
      manipulators = [
        (remap {
          from = "left_arrow";
          mods = [ "control" ];
          to = "left_arrow";
          toMods = [ "right_option" ];
        })
        (remap {
          from = "right_arrow";
          mods = [ "control" ];
          to = "right_arrow";
          toMods = [ "right_option" ];
        })
        (remap {
          from = "delete_or_backspace";
          mods = [ "control" ];
          optional = [ ];
          to = "delete_or_backspace";
          toMods = [ "right_option" ];
        })
        (remap {
          from = "delete_forward";
          mods = [ "control" ];
          optional = [ ];
          to = "delete_forward";
          toMods = [ "right_option" ];
        })
        (remap {
          from = "home";
          mods = [ "control" ];
          to = "up_arrow";
          toMods = [ "right_command" ];
        })
        (remap {
          from = "end";
          mods = [ "control" ];
          to = "down_arrow";
          toMods = [ "right_command" ];
        })
        (remap {
          from = "home";
          to = "left_arrow";
          toMods = [ "right_command" ];
        })
        (remap {
          from = "end";
          to = "right_arrow";
          toMods = [ "right_command" ];
        })
      ];
    }
    {
      description = "PC clipboard keys: Shift+Insert, Ctrl+Insert, Shift+Delete";
      manipulators = [
        (remap {
          from = "insert";
          mods = [ "shift" ];
          optional = [ ];
          to = "v";
          toMods = [ "right_command" ];
          conditions = [ ];
        })
        (remap {
          from = "insert";
          mods = [ "control" ];
          optional = [ ];
          to = "c";
          toMods = [ "right_command" ];
        })
        (remap {
          from = "delete_forward";
          mods = [ "shift" ];
          optional = [ ];
          to = "x";
          toMods = [ "right_command" ];
        })
      ];
    }
    {
      description = "Terminals: Ctrl+Shift+C/V copy and paste";
      manipulators =
        map
          (
            k:
            remap {
              from = k;
              mods = [
                "control"
                "shift"
              ];
              optional = [ ];
              to = k;
              toMods = [ "right_command" ];
              conditions = ifApps terminals;
            }
          )
          [
            "c"
            "v"
          ];
    }
    {
      description = "Browsers: Alt+Left/Right go back/forward";
      manipulators = [
        (remap {
          from = "left_arrow";
          mods = [ "option" ];
          optional = [ ];
          to = "open_bracket";
          toMods = [ "right_command" ];
          conditions = ifApps browsers;
        })
        (remap {
          from = "right_arrow";
          mods = [ "option" ];
          optional = [ ];
          to = "close_bracket";
          toMods = [ "right_command" ];
          conditions = ifApps browsers;
        })
      ];
    }
    {
      description = "Ctrl shortcuts act as Cmd outside terminals";
      manipulators = [
        (remap {
          from = "y";
          mods = [ "control" ];
          optional = [ ];
          to = "z";
          toMods = [
            "right_command"
            "shift"
          ];
        })
      ]
      ++ map (
        k:
        remap {
          from = k;
          mods = [ "control" ];
          to = k;
          toMods = [ "right_command" ];
        }
      ) ctrlToCmdKeys;
    }
  ];
in
{
  xdg.configFile."karabiner/karabiner.json".text = builtins.toJSON {
    profiles = [
      {
        name = "Default";
        selected = true;
        virtual_hid_keyboard.keyboard_type_v2 = "ansi";
        simple_modifications = [
          {
            from.key_code = "caps_lock";
            to = [ { key_code = "left_control"; } ];
          }
        ];
        complex_modifications.rules = rules;
      }
    ];
  };
}
