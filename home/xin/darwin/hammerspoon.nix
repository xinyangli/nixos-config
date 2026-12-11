# Linux-style keymap for keys arriving through lan-mouse.
#
# lan-mouse injects keys with CGEventPost, which never passes Karabiner's HID driver,
# so karabiner.nix does not apply to them. This event tap rewrites only events whose
# source process is lan-mouse, mirroring the Karabiner rules; the Mac's own keyboard
# is left to Karabiner. Hammerspoon itself is a cask in machines/canva-mbp.
{ lib, ... }:
let
  appIds = import ./app-ids.nix;
in
{
  home.file.".hammerspoon/init.lua".text = ''
    local appIds = ${lib.generators.toLua { } appIds}

    local function set(list)
      local s = {}
      for _, v in ipairs(list) do s[v] = true end
      return s
    end

    local terminals = set(appIds.terminals)
    local rawCtrlApps = set(appIds.terminals)
    for _, v in ipairs(appIds.vms) do rawCtrlApps[v] = true end
    local browsers = set(appIds.browsers)

    -- Ctrl+<key> acts as Cmd+<key> outside terminals. Not mapped: h (Cmd+H hides the app),
    -- y (redo, below), tab/space/` (already the same on macOS).
    local ctrlToCmd = set({
      "a", "b", "c", "d", "e", "f", "g", "i", "j", "k", "l", "m", "n", "o", "p", "q",
      "r", "s", "t", "u", "v", "w", "x", "z",
      "0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
      "-", "=", "[", "]", "\\", ";", ",", ".", "/",
    })

    local US = "com.apple.keylayout.US"
    local PINYIN = "com.apple.inputmethod.SCIM.ITABC"

    local km = hs.keycodes.map
    local types = hs.eventtap.event.types
    local sourcePid = hs.eventtap.event.properties.eventSourceUnixProcessID

    -- Frontmost app, tracked instead of queried on every key
    local frontApp = hs.application.frontmostApplication()
    local frontId = frontApp and frontApp:bundleID()
    appWatcher = hs.application.watcher.new(function(_, event, app)
      if event == hs.application.watcher.activated and app then
        frontId = app:bundleID()
      end
    end):start()

    -- Whether an event was injected by lan-mouse, cached per source pid
    local lanMousePids = {}
    local function fromLanMouse(e)
      local pid = e:getProperty(sourcePid)
      if not pid or pid == 0 then return false end
      local known = lanMousePids[pid]
      if known == nil then
        local comm = hs.execute("/bin/ps -p " .. pid .. " -o comm=") or ""
        known = comm:find("lan%-mouse") ~= nil
        lanMousePids[pid] = known
      end
      return known
    end

    local function hasOnly(flags, required, optional)
      for _, m in ipairs({ "cmd", "ctrl", "alt", "shift" }) do
        local has = flags[m] == true
        if required[m] then
          if not has then return false end
        elseif has and not (optional and optional[m]) then
          return false
        end
      end
      return true
    end

    -- Replace the modifiers (keeping fn, which macOS sets on arrow and navigation keys)
    -- and optionally the key
    local function rewrite(e, flags, mods, key)
      if key then e:setKeyCode(km[key]) end
      mods.fn = flags.fn
      e:setFlags(mods)
    end

    local function remapKey(e)
      local flags = e:getFlags()
      local key = km[e:getKeyCode()]
      local shift = flags.shift or nil

      if terminals[frontId] then
        if hasOnly(flags, { ctrl = true, shift = true }) and (key == "c" or key == "v") then
          rewrite(e, flags, { cmd = true }, nil)
        end
        return
      end
      if rawCtrlApps[frontId] then return end

      if hasOnly(flags, { ctrl = true }, { shift = true }) then
        if key == "left" or key == "right" then
          rewrite(e, flags, { alt = true, shift = shift }, nil)
        elseif (key == "delete" or key == "forwarddelete") and not shift then
          rewrite(e, flags, { alt = true }, nil)
        elseif key == "home" then
          rewrite(e, flags, { cmd = true, shift = shift }, "up")
        elseif key == "end" then
          rewrite(e, flags, { cmd = true, shift = shift }, "down")
        elseif key == "y" and not shift then
          rewrite(e, flags, { cmd = true, shift = true }, "z")
        elseif ctrlToCmd[key] then
          rewrite(e, flags, { cmd = true, shift = shift }, nil)
        end
      elseif hasOnly(flags, {}, { shift = true }) then
        if key == "home" then
          rewrite(e, flags, { cmd = true, shift = shift }, "left")
        elseif key == "end" then
          rewrite(e, flags, { cmd = true, shift = shift }, "right")
        end
      elseif browsers[frontId] and hasOnly(flags, { alt = true }) then
        if key == "left" then
          rewrite(e, flags, { cmd = true }, "[")
        elseif key == "right" then
          rewrite(e, flags, { cmd = true }, "]")
        end
      end
    end

    -- A lone tap (under 1s, like Karabiner's to_if_alone) of left Shift toggles
    -- U.S. / Pinyin. lan-mouse sends each modifier press/release as flagsChanged events
    -- with keycodes 0, <modifier>, 0; only the one carrying the modifier's keycode
    -- tells which key changed, so the keycode-0 ones are ignored.
    local shiftPressedAt = nil
    local function toggleInputSource()
      if hs.keycodes.currentSourceID() == US then
        hs.keycodes.currentSourceID(PINYIN)
      else
        hs.keycodes.currentSourceID(US)
      end
    end
    local function trackShift(e)
      local code = e:getKeyCode()
      if code == 0 then return end
      if code ~= km.shift then
        shiftPressedAt = nil
        return
      end
      local flags = e:getFlags()
      if flags.shift then
        shiftPressedAt = hasOnly(flags, { shift = true }) and hs.timer.secondsSinceEpoch() or nil
      else
        if shiftPressedAt and hs.timer.secondsSinceEpoch() - shiftPressedAt < 1 then
          hs.timer.doAfter(0, toggleInputSource)
        end
        shiftPressedAt = nil
      end
    end

    -- lan-mouse 0.11 forwards Wayland scroll values unchanged, but Wayland and macOS use
    -- opposite signs; combined with niri's natural scrolling that cancels out. Flip them
    -- so scrolling stays natural, as on the Linux side.
    -- Setting DeltaAxis makes macOS recompute PointDelta/FixedPtDelta, so read every
    -- field first and write DeltaAxis before the precise ones.
    local scrollFields = {}
    for _, axis in ipairs({ "1", "2" }) do
      for _, kind in ipairs({ "DeltaAxis", "PointDeltaAxis", "FixedPtDeltaAxis" }) do
        table.insert(scrollFields, hs.eventtap.event.properties["scrollWheelEvent" .. kind .. axis])
      end
    end
    local function flipScroll(e)
      local values = {}
      for i, field in ipairs(scrollFields) do values[i] = e:getProperty(field) end
      for i, field in ipairs(scrollFields) do e:setProperty(field, -values[i]) end
    end

    lanMouseTap = hs.eventtap.new({ types.keyDown, types.keyUp, types.flagsChanged, types.scrollWheel }, function(e)
      if not fromLanMouse(e) then return false end
      local t = e:getType()
      if t == types.scrollWheel then
        flipScroll(e)
      elseif t == types.flagsChanged then
        trackShift(e)
      else
        if t == types.keyDown then shiftPressedAt = nil end
        remapKey(e)
      end
      return false
    end):start()

    -- macOS disables a tap that is slow to answer; turn it back on
    lanMouseTapWatchdog = hs.timer.doEvery(5, function()
      if not lanMouseTap:isEnabled() then lanMouseTap:start() end
    end)

    -- Reload when home-manager replaces this file
    configWatcher = hs.pathwatcher.new(os.getenv("HOME") .. "/.hammerspoon/", hs.reload):start()

    -- Lets `hs -c '...'` (Hammerspoon.app/Contents/Frameworks/hs/hs) talk to this instance
    require("hs.ipc")

    hs.autoLaunch(true)
  '';
}
