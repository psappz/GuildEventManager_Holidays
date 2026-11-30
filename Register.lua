local ADDON, H = ...
-- Registered last: every holiday file has added its event types and guild achievements by now
local API = H.API
if not API then return end
local MOD = H.MOD

API.RegisterModule({
  id = MOD, nameKey = "HOL_MOD", version = 1, addon = "GuildEventManager_Holidays",
  requires = { api = 7 },
  areas = { "pvp", "pve" },
  eventTypes = H.TYPES,
  guildAchievements = H.GACH,
  about = { descKey = "HOL_ABOUT", points = { "HOL_ABOUT_1", "HOL_ABOUT_2", "HOL_ABOUT_3" }, get = "CurseForge: GuildEventManager Holidays" },
})

-- Demo for screenshots (/gem debug demo): Secret Santa and a snowball fight
local API = GuildEventManagerAPI
API.On("DEMO_START", function(info)
  local m, now, ev, L = info.members, info.now, info.store.events, H.L
  local sig, snow = {}, {}
  for i = 1, math.min(#m, 12) do sig[m[i]] = { on = true, st = "in", t = now - 3 * 86400 } end
  ev.demoSanta = { id = "demoSanta", type = "hol_wv_santa", name = L.HOL_T_SANTA, desc = "", leader = m[1], kind = "multiday",
    start = now - 2 * 86400, finish = now + 5 * 86400, group = "none", status = "running", signups = sig, scores = {},
    set = { budget = 50, giverGP = 10 }, upd = now, created = now - 6 * 86400, by = m[1] }
  local hits = { 42, 37, 35, 28, 22, 18 }
  for i, n in ipairs(hits) do if m[i + 2] then snow[m[i + 2]] = { v = n, at = now - i * 40 } end end
  ev.demoSnow = { id = "demoSnow", type = "hol_wv_snow", name = L.HOL_T_SNOW, desc = "", leader = m[3], kind = "short",
    start = now - 20 * 60, finish = now + 10 * 60, group = "none", status = "running", signups = sig, scores = snow,
    set = { who = "signed", balls = 0, gap = 5, gp1 = 30, gp2 = 20, gp3 = 10 }, upd = now, created = now - 86400, by = m[3] }
end)
