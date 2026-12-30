-- @description MIDI Production Center: export the latest pad performance to a MIDI item
-- @about
--   Puts what you just played on the pads in a new MIDI item, on a new track
--   below the plug-in's. It exports from the MIDI Production Center whose
--   window is focused, or the one on the selected track, or the only one.
--   Played with REAPER running, the item goes where you played it; otherwise it
--   starts at the edit cursor. The background loader doesn't need to be running.
--
-- Copyright (c) 2026 KallumS. GPL v3 (see LICENSE).

local dir = ({ reaper.get_action_context() })[2]:match("^(.*[/\\])")
local lib = dofile(dir .. "mpc_loader_lib.lua")

local TITLE = "MIDI Production Center"

local source, err = lib.choose_source()
if not source then
  reaper.MB(err, TITLE, 0)
  return
end

local MESSAGES = {
  [lib.X_NOTHING] = "There’s nothing to export yet.\n\nPlay some pads, then run this action again.",
  [lib.X_FAILED] = "REAPER couldn’t make the MIDI item, so nothing was added.",
  [lib.X_NO_ANSWER] = "The plug-in didn’t answer.\n\n" ..
    "It only runs while REAPER’s audio engine is running. Check that audio is on and the plug-in " ..
    "isn’t bypassed or offline. If it is running, update it: versions before 1.5 can’t export.",
}

local step = lib.start_export(source)
local function wait()
  local code, count, left = step()
  if not code then return reaper.defer(wait) end
  if code ~= lib.X_DONE then
    reaper.MB(MESSAGES[code], TITLE, 0)
  elseif left > 0 then
    reaper.MB(string.format("Only the last %d of the performance’s %d notes were exported.",
      count, count + left), TITLE, 0)
  end
end
wait()
