-- @description MIDI Production Center: background loader (enables the Load Item and Export buttons)
-- @about
--   Runs in the background. While it runs, the Load Item button in any
--   MIDI Production Center loads the currently selected MIDI item(s) into
--   that plug-in, and its Export button puts what its pads just played in a
--   new MIDI item. Run the action again to stop it. To have it always
--   available, add it to your startup actions (e.g. with SWS "Startup action"
--   or a __startup.lua script).
--
-- Copyright (c) 2026 KallumS. GPL v3 (see LICENSE).

local _, script, section, cmd = reaper.get_action_context()
local dir = script:match("^(.*[/\\])")
local lib = dofile(dir .. "mpc_loader_lib.lua")

-- running it again stops it
if reaper.set_action_options then reaper.set_action_options(1) end

reaper.gmem_attach(lib.GMEM)
reaper.SetToggleCommandState(section, cmd, 1)
reaper.RefreshToolbar2(section, cmd)

local beat = 0
local last_req = reaper.gmem_read(lib.G_REQ_SEQ)
local last_export = reaper.gmem_read(lib.G_XBTN_SEQ)
local exporting                  -- an export under way: { step = , req = }
reaper.gmem_write(lib.G_LOADER_VER, lib.LOADER_VER)

local function handle(id, req)
  local items = lib.selected_midi_items()
  if #items == 0 then return lib.report_error(req, lib.ERR_NO_ITEM) end
  if not lib.find_by_id(id) then return lib.report_error(req, lib.ERR_NO_PLUGIN) end
  local phrase = lib.read_phrase(items)
  if #phrase.notes == 0 then return lib.report_error(req, lib.ERR_NO_NOTES) end
  lib.send(id, phrase)
  reaper.MarkProjectDirty(0)
end

-- One export at a time; a click meanwhile waits its turn.
local function export()
  if not exporting then
    local req = reaper.gmem_read(lib.G_XBTN_SEQ)
    if req == last_export then return end
    last_export = req
    local inst = lib.find_by_id(math.floor(reaper.gmem_read(lib.G_XBTN_ID) + 0.5))
    if not inst then return lib.reply_export(req, lib.X_NO_PLUGIN) end
    exporting = { step = lib.start_export(inst), req = req }
  end
  local code, count, left = exporting.step()
  if code then
    lib.reply_export(exporting.req, code, count, left)
    exporting = nil
  end
end

local function loop()
  beat = beat + 1
  reaper.gmem_write(lib.G_HEARTBEAT, beat)
  local req = reaper.gmem_read(lib.G_REQ_SEQ)
  if req ~= last_req then
    last_req = req
    handle(math.floor(reaper.gmem_read(lib.G_REQ_ID) + 0.5), req)
  end
  export()
  reaper.defer(loop)
end

reaper.atexit(function()
  reaper.gmem_write(lib.G_LOADER_VER, 0)
  reaper.SetToggleCommandState(section, cmd, 0)
  reaper.RefreshToolbar2(section, cmd)
end)

loop()
