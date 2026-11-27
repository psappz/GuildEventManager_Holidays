local ADDON, H = ...
-- GuildEventManager Holidays (0.1): holiday events, built only on the public
-- API (GuildEventManagerAPI), as an outside developer would.
--
-- The guild master installs the whole module. Activities are split into areas:
--   * without area (always on): gift giving, Secret Santa
--   * pvp: snowball fight, snowball duels
--   * pve: hunt for the Greench
-- PvP and PvE stay locked until the guild master unlocks them
-- (Settings > Modules). Part 1 brings the Feast of Winter Veil.
local API = GuildEventManagerAPI
if not API then return end
H.API = API
H.L = API.L
H.MOD = "holidays"

-- Winter Veil as in Classic (16.12.–2.1., realm time); the guild may move it
API.AddHoliday({ id = "winterveil", nameKey = "HOL_WV", from = { 12, 16 }, to = { 1, 2 }, lead = 14,
  icon = "Interface\\Icons\\INV_Holiday_Christmas_Present_01" })
-- the holidays of this module, in calendar order from the start of the year (Festivals.lua adds more)
H.HOLIDAYS = { "winterveil" }

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
-- a stable number from a text (the event id): every client gets the same
function H.Hash(s)
  local h = 5381
  s = tostring(s or "")
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  return h
end

-- shuffle with a seed (Park–Miller), the same on every client
function H.Shuffle(list, seed)
  local out = {}
  for i, v in ipairs(list) do out[i] = v end
  local x = (seed % 2147483646) + 1
  for i = #out, 2, -1 do
    x = (x * 16807) % 2147483647
    local j = (x % i) + 1
    out[i], out[j] = out[j], out[i]
  end
  return out
end

-- members signed up with "in" (or "late"), sorted by key
function H.Participants(e)
  local out = {}
  for _, s in ipairs(API.GetSignups(e) or {}) do
    if s.st == "in" or s.st == "late" then out[#out + 1] = s.key end
  end
  table.sort(out)
  return out
end

function H.Store() return API.Storage("holidays") end

-- running events of a type that I take part in
function H.MyRunning(typeId)
  local out = {}
  for _, e in ipairs(API.GetEvents(function(e) return e.type == typeId end)) do
    if API.ContestRunning(e) and API.IsSigned(e) then out[#out + 1] = e end
  end
  return out
end

function H.Me() return API.PlayerKey() end
