-- NOT LOADED (not in the TOC). Crashin' Thrashin' Racer duels, taken out on 25.11.2026:
-- the racer came with patch 2.4.3 and may not exist in WoW Forever. Kept for later.
-- Needs H.Duels, countMine and the manual duel flow from WinterVeil.lua.
local ADDON, H = ...
---------------------------------------------------------------------------
-- Automatic racer duels (idea of 25.11.): both drivers sit in their racer,
-- one challenges, the other accepts. Whoever falls out of his racer first
-- loses. Every client watches only its own racer; when it is gone, it tells
-- the opponent at once. The client that hears "out" while its own racer is
-- still there has won. Both out before hearing the other: no result.
---------------------------------------------------------------------------
-- Is the player in his racer? true / false, nil = this client cannot tell.
-- Signals (WoW Forever is unproven, so several): an aura with the racer's
-- name, a vehicle, the possess bar.
function H.RacerSignals()
  local sig = { aura = nil, vehicle = nil, possess = nil }
  local name = (L.HOL_RACER_AURA or "Crashin' Thrashin' Racer"):lower()
  local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
  if get then
    sig.aura = false
    for i = 1, 40 do
      local ok, a = pcall(get, "player", i, "HELPFUL")
      if not ok or type(a) ~= "table" then break end
      local ok2, n = pcall(function() return type(a.name) == "string" and a.name:lower() or nil end)
      if ok2 and n and n:find(name, 1, true) then sig.aura = true; break end
    end
  end
  if UnitInVehicle then local ok, v = pcall(UnitInVehicle, "player"); if ok and type(v) == "boolean" then sig.vehicle = v end end
  if IsPossessBarVisible then local ok, v = pcall(IsPossessBarVisible); if ok and type(v) == "boolean" then sig.possess = v end end
  return sig
end

function H.InRacer()
  local s = H.RacerSignals()
  if s.aura or s.vehicle or s.possess then return true end
  if s.aura == false or s.vehicle == false or s.possess == false then return false end
  return nil
end

local live = {}   -- duel id -> { ev, a, b, opp, state = "ask"|"on"|"done", started }
H.Live = live

local function finish(id, winner, loser)
  local x = live[id]
  if not x or x.state == "done" then return end
  x.state = "done"
  duels()[id] = { ev = x.ev, w = winner, l = loser, by = x.a, at = API.Now(), ok = true, auto = true }
  if winner == H.Me() then
    API.Send(MOD, "WIN", { id = id, ev = x.ev, w = winner, l = loser })
    API.Alert(L.HOL_AUTO_WON:format(API.DisplayName(loser)))
  else
    API.Print(L.HOL_AUTO_LOST:format(API.DisplayName(winner)))
  end
  countMine()
  API.Refresh()
end

-- own racer gone during a running duel: tell the opponent
local function checkOwn()
  local me = H.Me()
  local t = GetTime and GetTime() or 0
  local inR = H.InRacer()
  for id, x in pairs(live) do
    -- out only if the racer stays gone for half a second (an aura can flicker when it refreshes)
    if x.state == "on" and inR == false and not x.falseSince then x.falseSince = t
    elseif inR ~= false then x.falseSince = nil end
    if x.state == "on" and inR == false and x.falseSince and t - x.falseSince >= 0.5 then
      x.outAt = API.Now()
      API.Send(MOD, "OUT", { id = id })
      if x.oppOut then x.state = "done"           -- both out: no result
      else finish(id, x.opp, me) end
    elseif x.state == "on" and API.Now() - (x.started or 0) > 600 then
      x.state = "done"                            -- ten minutes without result: void
      API.Print(L.HOL_AUTO_VOID:format(API.DisplayName(x.opp)))
    end
  end
  local any = false
  for _, x in pairs(live) do if x.state == "on" then any = true end end
  if any then API.Schedule("gemHolRacer", 0.3, checkOwn) end
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("UNIT_AURA")
watcher:RegisterEvent("UNIT_EXITED_VEHICLE")
watcher:SetScript("OnEvent", function(_, ev, unit)
  if unit ~= "player" then return end
  for _, x in pairs(live) do if x.state == "on" then API.SafeCall("holRacer", checkOwn); return end end
end)

-- challenge a signed-up driver (both in the racer)
function H.Challenge(e, opponent)
  local me = H.Me()
  if not (e and opponent and opponent ~= me) then return false end
  if not API.ContestRunning(e) then API.Print(L.HOL_DUEL_NOT_RUNNING); return false end
  if not API.IsSigned(e, opponent) then API.Print(L.HOL_DUEL_NOT_SIGNED:format(API.DisplayName(opponent))); return false end
  local inR = H.InRacer()
  if inR == nil then API.Print(L.HOL_AUTO_UNKNOWN); return false end
  if not inR then API.Print(L.HOL_AUTO_NOT_IN); return false end
  local id = me .. ":c" .. API.Now()
  live[id] = { ev = e.id, a = me, b = opponent, opp = opponent, state = "ask" }
  API.Send(MOD, "CHAL", { id = id, ev = e.id, to = opponent })
  API.Print(L.HOL_AUTO_SENT:format(API.DisplayName(opponent)))
  API.Refresh()
  return true
end

local function start(id)
  local x = live[id]
  if not x then return end
  x.state, x.started = "on", API.Now()
  API.Alert(L.HOL_AUTO_GO:format(API.DisplayName(x.opp)))
  API.Schedule("gemHolRacer", 0.3, checkOwn)
  API.Refresh()
end

API.Listen(MOD, "CHAL", function(data, from)
  if type(data) ~= "table" or type(data.id) ~= "string" or data.to ~= H.Me() or not from then return end
  local e = API.GetEvent(data.ev)
  if not e or e.type ~= "hol_wv_racer" or not API.ContestRunning(e) or not API.IsSigned(e) then return end
  live[data.id] = { ev = data.ev, a = from, b = H.Me(), opp = from, state = "ask" }
  API.Widgets.Dialog({ text = L.HOL_AUTO_Q:format(API.DisplayName(from)), accept = L.HOL_AUTO_ACCEPT, cancel = L.HOL_DUEL_NO,
    onAccept = function()
      local inR = H.InRacer()
      if inR ~= true then
        API.Print(inR == nil and L.HOL_AUTO_UNKNOWN or L.HOL_AUTO_NOT_IN)
        API.Send(MOD, "CHALNO", { id = data.id, why = inR == nil and "unknown" or "notin" })
        live[data.id] = nil
        return
      end
      API.Send(MOD, "CHALOK", { id = data.id })
      start(data.id)
    end })
end)

API.Listen(MOD, "CHALOK", function(data, from)
  local x = type(data) == "table" and live[data.id]
  if x and x.state == "ask" and from == x.opp then start(data.id) end
end)

API.Listen(MOD, "CHALNO", function(data, from)
  local x = type(data) == "table" and live[data.id]
  if x and from == x.opp then
    live[data.id] = nil
    API.Print(L.HOL_AUTO_DECLINED:format(API.DisplayName(from)))
    API.Refresh()
  end
end)

-- the opponent fell out: if my racer is still there, I have won
API.Listen(MOD, "OUT", function(data, from)
  local x = type(data) == "table" and live[data.id]
  if not x or from ~= x.opp or x.state ~= "on" then return end
  x.oppOut = true
  if H.InRacer() == false then x.state = "done"; return end   -- both out before hearing it: no result
  finish(data.id, H.Me(), from)
end)

-- everybody else keeps the result (lists, leaders)
API.Listen(MOD, "WIN", function(data, from)
  if type(data) ~= "table" or type(data.id) ~= "string" or data.w ~= from or type(data.l) ~= "string" then return end
  if duels()[data.id] then return end
  duels()[data.id] = { ev = data.ev, w = data.w, l = data.l, by = from, at = API.Now(), ok = true, auto = true, counted = true }
  API.Refresh()
end)

-- my running or asked duel (for the page)
function H.MyLive()
  for id, x in pairs(live) do if x.state == "ask" or x.state == "on" then return id, x end end
  return nil
end


local racer = {
  id = "hol_wv_racer", nameKey = "HOL_T_RACER", descKey = "HOL_T_RACER_D", icon = ICON_RACER, area = "pvp",
  kind = "short", group = "none", remind = true, color = { 0.9, 0.45, 0.15 }, holiday = "winterveil",
  settings = { num("maxSame", "HOL_S_MAXSAME", 3, 20), num("gp1", "HOL_S_GP1", 30), num("gp2", "HOL_S_GP2", 20), num("gp3", "HOL_S_GP3", 10) },
  contest = {
    rank = "high", ties = "shared",
    places = function(e) local s = API.EventSettings(e); return { tonumber(s.gp1) or 0, tonumber(s.gp2) or 0, tonumber(s.gp3) or 0 } end,
    format = function(v) return L.HOL_WINS:format(v) end,
  },
  reminders = { { before = 30 * 60, textKey = "HOL_REMIND_RACER", checklist = { "HOL_CL_RACER_TOY", "HOL_CL_RACER_PLACE" } } },
  rules = function(e)
    local s = API.EventSettings(e)
    return {
      { icon = "info", title = L.HOL_RR1_T, text = L.HOL_RR1 },
      { icon = "sword", title = L.HOL_RR2_T, text = L.HOL_RR2 },
      { icon = "check", title = L.HOL_RR3_T, text = L.HOL_RR3 },
      { icon = "trophy", title = L.HOL_RR4_T, text = L.HOL_RR4:format(s.gp1 or 0, s.gp2 or 0, s.gp3 or 0, s.maxSame or 0) },
    }
  end,
}
