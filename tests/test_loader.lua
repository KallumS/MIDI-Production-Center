-- Tests the loader scripts' library against a mock of the ReaScript API.
--
--   lua5.4 tests/test_loader.lua          run the checks
--   lua5.4 tests/test_loader.lua --dump   print the gmem a load writes (used by
--                                         test_mpc.py to feed the real plug-in)
--   lua5.4 tests/test_loader.lua --export reads the gmem of an export the real
--                                         plug-in answered, makes the item, and
--                                         prints the gmem of loading it again

local here = arg[0]:match("^(.*[/\\])") or "./"
local LIB = here .. "../Scripts/MIDI Production Center/mpc_loader_lib.lua"

---------------------------------------------------------------------------
-- mock REAPER: 120 BPM, 4/4, so 1 second = 2 quarter notes; 960 PPQ
---------------------------------------------------------------------------
local gmem = {}
local tracks, master = {}, { name = "master", fx = {} }
local selected = {}
local focused = nil
local proj_markers = {}

reaper = {}
function reaper.gmem_attach(name) reaper._gname = name end
function reaper.gmem_write(i, v) gmem[i] = v end
function reaper.gmem_read(i) return gmem[i] or 0 end
function reaper.TimeMap2_timeToQN(_, t) return t * 2 end
function reaper.TimeMap2_QNToTime(_, q) return q / 2 end
function reaper.TimeMap_GetTimeSigAtTime(_, _) return 4, 4, 120 end
function reaper.GetMasterTrack() return master end
function reaper.CountTracks() return #tracks end
function reaper.GetTrack(_, i) return tracks[i + 1] end
function reaper.TrackFX_GetCount(tr) return #tr.fx end
function reaper.TrackFX_GetNumParams(tr, fx) return #tr.fx[fx + 1].params end
function reaper.TrackFX_GetParamName(tr, fx, p) return true, tr.fx[fx + 1].params[p + 1][1] end
function reaper.TrackFX_GetParam(tr, fx, p) return tr.fx[fx + 1].params[p + 1][2], 0, 1 end
function reaper.GetTouchedOrFocusedFX(_)
  if not focused then return false end
  return true, focused.trackidx, -1, -1, focused.fx, 0
end
function reaper.CountSelectedMediaItems() return #selected end
function reaper.GetSelectedMediaItem(_, i) return selected[i + 1] end
function reaper.GetActiveTake(item) return item.take end
function reaper.TakeIsMIDI(take) return take.midi end
function reaper.GetMediaItem_Track(item) return item.track end
function reaper.GetMediaItemInfo_Value(item, k)
  if k == "D_POSITION" then return item.pos end
  if k == "D_LENGTH" then return item.len end
  if k == "B_LOOPSRC" then return item.loop and 1 or 0 end
  return 0
end
function reaper.GetMediaItemTakeInfo_Value(take, k)
  if k == "D_PLAYRATE" then return 1 end
  if k == "D_STARTOFFS" then return take.offs or 0 end
  return 0
end
function reaper.GetMediaItemTake_Source(take) return take end
function reaper.GetMediaSourceLength(take) return take.srclen, true end
function reaper.MIDI_CountEvts(take) return true, #take.notes, 0, 0 end
function reaper.MIDI_GetNote(take, i)
  local n = take.notes[i + 1]
  return true, false, n.muted or false, n.s, n.e, n.ch or 0, n.p, n.v
end
-- ppq 0 = the item's source start
function reaper.MIDI_GetProjQNFromPPQPos(take, ppq) return take.item.pos * 2 - (take.offs or 0) * 2 + ppq / 960 end
function reaper.GetNumTakeMarkers(take) return #(take.markers or {}) end
function reaper.GetTakeMarker(take, i) return take.markers[i + 1], "" end
function reaper.CountProjectMarkers() return #proj_markers, #proj_markers, 0 end
function reaper.EnumProjectMarkers3(_, i)
  local m = proj_markers[i + 1]
  if not m then return 0 end
  return i + 1, m.rgn or false, m.pos, 0, "", i
end
function reaper.GetTakeName(take) return take.name or "" end

-- making tracks and items, for exports. 4/4, so a bar is four beats.
local cursor, now, messages, undo, refresh = 0, 0, {}, {}, 0
local refuse_notes = false
function reaper.GetCursorPosition() return cursor end
function reaper.time_precise() return now end
function reaper.MB(text) messages[#messages + 1] = text end
function reaper.TimeMap_QNToMeasures(_, qn)
  local m = math.floor(qn / 4)
  return m + 1, m * 4, m * 4 + 4
end
function reaper.GetMediaTrackInfo_Value(tr, k)
  if k == "I_FOLDERDEPTH" then return tr.depth or 0 end
  assert(k == "IP_TRACKNUMBER", k)
  for i, t in ipairs(tracks) do if t == tr then return i end end
  return -1
end
local selected_tracks = {}
function reaper.CountSelectedTracks() return #selected_tracks end
function reaper.GetSelectedTrack(_, i) return selected_tracks[i + 1] end
function reaper.InsertTrackAtIndex(i, _) table.insert(tracks, i + 1, { fx = {}, items = {} }) end
function reaper.DeleteTrack(tr)
  for i, t in ipairs(tracks) do if t == tr then table.remove(tracks, i) return end end
end
function reaper.GetSetMediaTrackInfo_String(tr, k, v) assert(k == "P_NAME"); tr.name = v end
function reaper.GetSetMediaItemTakeInfo_String(take, k, v) assert(k == "P_NAME"); take.name = v end
function reaper.CreateNewMIDIItemInProj(tr, t0, t1, qn)
  assert(qn == false and t1 > t0)
  local take = { midi = true, notes = {} }
  local it = { track = tr, pos = t0, len = t1 - t0, take = take }
  take.item = it
  tr.items[#tr.items + 1] = it
  return it
end
function reaper.MIDI_GetPPQPosFromProjQN(take, qn) return (qn - take.item.pos * 2) * 960 end
function reaper.MIDI_InsertNote(take, sel, muted, s, e, ch, p, v, nosort)
  assert(s == math.floor(s) and e > s and nosort == true and not sel and not muted)
  assert(ch >= 0 and ch <= 15 and p >= 0 and p <= 127 and v >= 1 and v <= 127)
  if not refuse_notes then take.notes[#take.notes + 1] = { s = s, e = e, p = p, v = v, ch = ch } end
end
function reaper.MIDI_Sort() end
function reaper.Undo_BeginBlock() undo[#undo + 1] = "begin" end
function reaper.Undo_EndBlock(name) undo[#undo + 1] = name end
function reaper.PreventUIRefresh(n) refresh = refresh + n end
function reaper.TrackList_AdjustWindows() end
function reaper.UpdateArrange() end
function reaper.MarkProjectDirty() end
function reaper.SetToggleCommandState() end
function reaper.RefreshToolbar2() end
-- a script runs once, then whatever it deferred is run by step()
local deferred, at_exit
function reaper.defer(f) deferred = f end
function reaper.atexit(f) at_exit = f end
local function run_script(name)
  deferred, at_exit = nil, nil
  local path = here .. "../Scripts/MIDI Production Center/" .. name
  function reaper.get_action_context() return true, path, 0, 0 end
  dofile(path)
end
local function step(seconds)
  now = now + (seconds or 0.03)
  local f = deferred
  deferred = nil
  if f then f() end
end

local function mpc_fx(id)
  return { params = { { "Chop Mode", 0 }, { "Transient Sensitivity", 60 }, { "Instance ID", id }, { "Bypass", 0 } } }
end

local function item(track, pos, len, notes, extra)
  local take = { midi = true, notes = notes, name = extra and extra.name, markers = extra and extra.markers,
                 srclen = extra and extra.srclen, offs = extra and extra.offs }
  local it = { track = track, pos = pos, len = len, take = take, loop = extra and extra.loop }
  take.item = it
  return it
end

local function q(beats) return beats * 960 end

---------------------------------------------------------------------------
local lib = dofile(LIB)
local pass, fail = 0, 0
local function check(label, cond, detail)
  if cond then pass = pass + 1 else fail = fail + 1 end
  print(string.format("  %-58s %s%s", label, cond and "ok" or "FAIL", (not cond and detail) and ("   " .. tostring(detail)) or ""))
end

local t1 = { name = "drums", fx = { { params = { { "Gain", 0 } } }, mpc_fx(424242) } }
local t2 = { name = "keys", fx = { mpc_fx(777777) } }
tracks = { t1, t2 }

-- an item at 2 s (= beat 4), 4 beats long, with notes, a muted note, a note
-- running past the item end and one starting before the item
local notes = {
  { s = q(0), e = q(0.5), p = 36, v = 100 },
  { s = q(1), e = q(1.5), p = 38, v = 90, ch = 9 },
  { s = q(2), e = q(2.25), p = 42, v = 80, muted = true },
  { s = q(3), e = q(6), p = 60, v = 70 },
}
local a = item(t1, 2, 2, notes, { name = "Beat A", markers = { 1 } })   -- take marker 1 s into the source = beat 2 of the item
selected = { a }

if arg[1] == "--dump" then
  local ph = lib.read_phrase(lib.selected_midi_items())
  gmem[0] = 41
  lib.send(424242, ph)
  local keys = {}
  for k in pairs(gmem) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do print(k .. "=" .. string.format("%.17g", gmem[k])) end
  os.exit(0)
end

if arg[1] == "--export" then
  for line in io.lines() do
    local k, v = line:match("^(%-?%d+)=(.+)$")
    gmem[tonumber(k)] = tonumber(v)
  end
  local take = lib.read_take(gmem[52])
  assert(lib.place_take(t1, take), "not placed")
  selected = { tracks[2].items[1] }
  gmem = { [0] = 41 }
  lib.send(424242, lib.read_phrase(lib.selected_midi_items()))
  for k, v in pairs(gmem) do print(k .. "=" .. string.format("%.17g", v)) end
  os.exit(0)
end

print("\nloader library")
local items = lib.selected_midi_items()
check("finds the selected MIDI item", #items == 1)
local ph = lib.read_phrase(items)
check("muted notes skipped", #ph.notes == 3, #ph.notes)
check("positions relative to the item start", ph.notes[1][1] == 0 and ph.notes[2][1] == 1)
check("notes clipped at the item end", math.abs(ph.notes[3][2] - 1) < 1e-9, ph.notes[3][2])
check("channel carried", ph.notes[2][5] == 9)
check("length = item length in beats", ph.length == 4, ph.length)
check("take marker becomes a chop point (beat 2)", #ph.markers == 1 and math.abs(ph.markers[1] - 2) < 1e-9, ph.markers[1])
check("tempo and time signature", ph.tempo == 120 and ph.tsn == 4 and ph.tsd == 4)
check("name from the take", ph.name == "Beat A")

proj_markers = { { pos = 3.5 }, { pos = 10 }, { pos = 2.5, rgn = true } }
ph = lib.read_phrase(lib.selected_midi_items())
check("project markers inside the item are added, others ignored",
  #ph.markers == 2 and math.abs(ph.markers[2] - 3) < 1e-9)
proj_markers = {}

-- looped item: 2-beat source repeated over 6 beats
local lp = item(t1, 0, 3, { { s = q(0), e = q(0.25), p = 40, v = 100 }, { s = q(1), e = q(1.25), p = 41, v = 100 } },
  { loop = true, srclen = 2 })
selected = { lp }
ph = lib.read_phrase(lib.selected_midi_items())
check("looped items are unrolled", #ph.notes == 6 and ph.notes[5][1] == 4, #ph.notes)

-- two items become one phrase
local b1 = item(t1, 0, 1, { { s = q(0), e = q(1), p = 50, v = 100 } })
local b2 = item(t1, 2, 1, { { s = q(0), e = q(1), p = 52, v = 100 } })
selected = { b1, b2 }
ph = lib.read_phrase(lib.selected_midi_items())
check("several items make one phrase", #ph.notes == 2 and ph.notes[2][1] == 4 and ph.length == 6, ph.length)

check("instances found by their parameters", #lib.find_instances() == 2)
local target = lib.choose_target({ { item = a } })
check("target: the instance on the item's track", target and target.id == 424242)
focused = { trackidx = 1, fx = 0 }
target = lib.choose_target({ { item = a } })
check("target: a focused instance wins", target and target.id == 777777)
focused = nil
tracks = { { fx = {} } }
local none, msg = lib.choose_target({ { item = a } })
check("no instance -> a helpful message", none == nil and msg:find("Add", 1, true))
tracks = { t1, t2 }

gmem = {}
gmem[0] = 5
selected = { a }
ph = lib.read_phrase(lib.selected_midi_items())
local seq = lib.send(424242, ph)
check("send writes the sequence last and bumps it", seq == 6 and gmem[0] == 6)
check("send layout: target, count, length, tempo", gmem[1] == 424242 and gmem[2] == 3 and gmem[3] == 4 and gmem[4] == 120)
check("send layout: notes from slot 100", gmem[100] == 0 and gmem[102] == 36 and gmem[107] == 38)
check("send layout: markers and name", gmem[7] == 1 and gmem[60000] == 2 and gmem[8] == 6 and gmem[61000] == 66)
check("not acked until the plug-in answers", not lib.acked(seq))
gmem[10] = seq
check("acked", lib.acked(seq))

---------------------------------------------------------------------------
print("\nexporting a performance")
-- what the plug-in does when it is asked
local function answer(perf, time, left)
  for i, n in ipairs(perf) do
    for k = 1, 5 do gmem[70000 + (i - 1) * 5 + k - 1] = n[k] end
  end
  gmem[53], gmem[54], gmem[55] = #perf, left or 0, time or -1
  gmem[52] = gmem[51]
end
local function project()
  t1.depth, t2.depth = nil, nil
  tracks, selected_tracks, focused = { t1, t2 }, {}, nil
  gmem, messages, undo, refresh, cursor = {}, {}, {}, 0, 0
end
local PERF = { { 1, 0.5, 60, 100, 0 }, { 2.25, 1, 62, 90, 9 }, { 2.25, 0.00001, 64, 1, 0 } }

project()
local req = lib.ask_take(424242)
check("asks the instance", gmem[50] == 424242 and gmem[51] == req)
check("no answer yet", lib.read_take(req) == nil)
answer(PERF, 5)                             -- played from 5 s = beat 10
local got = lib.read_take(req)
check("reads the answer", #got.notes == 3 and got.time == 5 and got.left == 0 and got.notes[2][5] == 9)
check("places it", lib.place_take(t1, got))
local new = tracks[2]
local made = new.items[1]
check("on a new track below the plug-in's", #tracks == 3 and tracks[1] == t1 and tracks[3] == t2 and #new.fx == 0)
check("the item covers whole bars (beats 8 to 16)", made.pos == 4 and made.len == 4, made.pos .. " " .. made.len)
local mn = made.take.notes
check("notes where they were played", mn[1].s == q(3) and mn[1].e == q(3.5) and mn[2].s == q(4.25) and mn[2].ch == 9, mn[1].s)
check("pitch and velocity kept", mn[1].p == 60 and mn[1].v == 100 and mn[3].v == 1)
check("the shortest note still has a length", mn[3].e == mn[3].s + 1)
check("one undo step, and the screen let go", #undo == 2 and undo[1] == "begin" and undo[2]:find("export performance", 1, true) and refresh == 0)
check("track and item named", new.name == "Pad performance" and made.take.name == "Pad performance")

project()
cursor = 1.25                               -- beat 2.5
lib.place_take(t1, { notes = { { 0, 0.5, 60, 100, 0 }, { 3, 0.25, 60, 100, 0 } }, left = 0 })
made = tracks[2].items[1]
check("REAPER stopped: from the edit cursor, in whole beats", made.pos == 1.25 and made.len == 2
  and made.take.notes[1].s == 0 and made.take.notes[2].s == q(3), made.pos .. " " .. made.len)
project()
lib.place_take(t1, { notes = { { 3.9999, 4.0001, 60, 100, 0 } }, left = 0, time = 0 })
made = tracks[2].items[1]
check("a note on a bar line doesn't add a bar", made.pos == 2 and made.len == 2 and made.take.notes[1].s == 0, made.pos .. " " .. made.len)

-- folders: 1 = begins a folder, -1 = its last track
local function place_in(depths, k)
  project()
  tracks = {}
  for i, d in ipairs(depths) do tracks[i] = { fx = {}, depth = d } end
  lib.place_take(tracks[k], { notes = PERF, left = 0 })
  for i, t in ipairs(tracks) do if t.items then return i end end
end
check("on a folder track: after everything in it", place_in({ 1, 0, -1, 0 }, 1) == 4)
check("... with a folder inside it", place_in({ 1, 1, -1, -1, 0 }, 1) == 5)
check("... or one that never ends", place_in({ 1, 0, 0 }, 1) == 4)
check("inside a folder: right below", place_in({ 1, 0, -1, 0 }, 2) == 3)
project()
lib.place_take(master, { notes = PERF, left = 0 })
check("on the master track: at the end", tracks[3].items ~= nil)

project()
refuse_notes = true
check("if the notes don't go in, nothing is left behind",
  not lib.place_take(t1, { notes = PERF, left = 0 }) and #tracks == 2 and #undo == 2 and refresh == 0)
refuse_notes = false

project()
none, msg = lib.choose_source()
check("two instances and no clue: it asks which", none == nil and msg:find("more than one", 1, true))
selected_tracks = { t2 }
check("the one on the selected track", lib.choose_source().id == 777777)
focused = { trackidx = 0, fx = 1 }
check("the one whose window is in front wins", lib.choose_source().id == 424242)
project(); tracks = { t2 }
check("the only one", lib.choose_source().id == 777777)

print("\nthe scripts themselves")
local EXPORT, LOADER = "MPC - Export performance to MIDI item.lua", "MPC - Loader (background).lua"
project(); tracks = { t2 }
run_script(EXPORT); step(); step()
check("action: waits for the answer", deferred and #messages == 0 and #tracks == 1)
answer(PERF, 0); step()
check("action: makes the item and ends", #tracks == 2 and not deferred and #messages == 0)
run_script(EXPORT); answer(PERF, 0, 7); step()
check("action: says if some were left out", messages[1] and messages[1]:find("last 3 of the performance’s 10", 1, true), messages[1])
messages = {}
run_script(EXPORT); answer({}); step()
check("action: nothing played", #messages == 1 and messages[1]:find("nothing to export", 1, true) and not deferred)
messages = {}
run_script(EXPORT); step(2); step(2)
check("action: no answer", #messages == 1 and messages[1]:find("didn’t answer", 1, true) and not deferred)
project(); tracks = {}
run_script(EXPORT)
check("action: no plug-in", #messages == 1 and not deferred)

local function press(id) gmem[24] = id; gmem[25] = (gmem[25] or 0) + 1 end
project(); press(424242)                    -- from before the loader started
run_script(LOADER); step()
check("loader: ignores an old press, says what it can do", gmem[51] == nil and gmem[31] == 2 and gmem[30] > 0)
press(777777); step()
check("loader: asks the right plug-in", gmem[50] == 777777 and gmem[51] == 1 and gmem[26] == nil)
step(); answer(PERF, 0, 2); step()
check("loader: item made, and the window told", tracks[3].items and gmem[26] == 2 and gmem[27] == 0 and gmem[28] == 3 and gmem[29] == 2)
press(424242); step(); press(777777); step()
check("loader: a second press waits its turn", gmem[50] == 424242)
answer(PERF, 0); step(); step()
check("... and gets it", gmem[26] == 3 and gmem[50] == 777777 and gmem[51] == 3)
answer({}); step()
check("loader: nothing played", gmem[26] == 4 and gmem[27] == 2)
press(5); step()
check("loader: plug-in not found", gmem[26] == 5 and gmem[27] == 1)
press(424242); step(); step(4)
check("loader: no answer", gmem[26] == 6 and gmem[27] == 4)
selected = { a }; gmem[20] = 424242; gmem[21] = 1; step()
check("loader: Load Item still works", gmem[0] == 1 and gmem[1] == 424242 and gmem[2] == 3)
local before = gmem[30]; step()
check("loader: keeps running", gmem[30] == before + 1 and deferred ~= nil and #messages == 0)
at_exit()
check("loader: takes its version back when it stops", gmem[31] == 0)

print(string.format("\n%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
