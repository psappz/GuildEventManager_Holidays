local ADDON, H = ...
-- Lunar Festival and Love is in the Air (part 2 of the holiday module).
-- Both were in the original game (patch 1.9), so they should be in WoW
-- Forever too. Dates as in Classic (they move a little every year): the
-- guild leadership moves them on the holiday page.
--
--   hol_lf_rally  Elder rally: Coins of Ancestry (item 21100, one per elder) collected during the event
--   hol_lf_meet   Lunar Festival meeting in Moonglade (fireworks)
--   hol_lv_ball   Love is in the Air: the guild ball
-- Noblegarden is left out: unclear whether WoW Forever has it.
local API = H.API
if not API then return end
local L, MOD = H.L, H.MOD

API.AddHoliday({ id = "lunar", nameKey = "HOL_LF", from = { 1, 27 }, to = { 2, 16 }, lead = 14, icon = "Interface\\Icons\\INV_Misc_ElvenCoins" })
API.AddHoliday({ id = "love", nameKey = "HOL_LV", from = { 2, 7 }, to = { 2, 20 }, lead = 14, icon = "Interface\\Icons\\INV_ValentinesCard02" })
table.insert(H.HOLIDAYS, 1, "lunar")
table.insert(H.HOLIDAYS, 2, "love")

local COIN = 21100   -- Coin of Ancestry
local ICON_RALLY, ICON_MEET, ICON_BALL = "Interface\\Icons\\INV_Misc_ElvenCoins", "Interface\\Icons\\INV_Misc_MissileSmall_Red", "Interface\\Icons\\INV_ValentinesCard02"
H.ICONS.hol_lf_rally, H.ICONS.hol_lf_meet, H.ICONS.hol_lv_ball = ICON_RALLY, ICON_MEET, ICON_BALL

local function num(id, labelKey, default, max)
  return { id = id, kind = "number", labelKey = labelKey, default = default, min = 0, max = max or 500 }
end

-- coins gained while a rally runs (the count in the bags goes up)
API.WatchItem(COIN)
API.OnGame("itemcount", function(x)
  if x.item ~= COIN or not x.prev or x.count <= x.prev then return end
  for _, e in ipairs(H.MyRunning("hol_lf_rally")) do API.AddScore(e, x.count - x.prev) end
end, MOD)

local rally = {
  id = "hol_lf_rally", nameKey = "HOL_T_RALLY", descKey = "HOL_T_RALLY_D", icon = ICON_RALLY,
  kind = "multiday", group = "none", remind = true, color = { 0.85, 0.7, 0.3 }, holiday = "lunar",
  settings = { num("gp1", "HOL_S_GP1", 30), num("gp2", "HOL_S_GP2", 20), num("gp3", "HOL_S_GP3", 10) },
  contest = {
    rank = "high", ties = "shared",
    places = function(e) local s = API.EventSettings(e); return { tonumber(s.gp1) or 0, tonumber(s.gp2) or 0, tonumber(s.gp3) or 0 } end,
    format = function(v) return L.HOL_COINS:format(v) end,
  },
  rules = function(e)
    local s = API.EventSettings(e)
    return {
      { icon = "info", title = L.HOL_RL1_T, text = L.HOL_RL1 },
      { icon = "check", title = L.HOL_RL2_T, text = L.HOL_RL2 },
      { icon = "trophy", title = L.HOL_RL3_T, text = L.HOL_RL3:format(s.gp1 or 0, s.gp2 or 0, s.gp3 or 0) },
    }
  end,
}

local meet = {
  id = "hol_lf_meet", nameKey = "HOL_T_LFMEET", descKey = "HOL_T_LFMEET_D", icon = ICON_MEET,
  kind = "short", group = "none", remind = true, color = { 0.9, 0.4, 0.3 }, holiday = "lunar",
  settings = { { id = "meet", kind = "text", labelKey = "HOL_S_MEET", default = "" } },
  rules = function(e)
    local s = API.EventSettings(e)
    return {
      { icon = "clock", title = L.HOL_RM1_T, text = (s.meet and s.meet ~= "") and L.HOL_RM1:format(s.meet) or L.HOL_RM1_NONE },
      { icon = "info", title = L.HOL_RM2_T, text = L.HOL_RM2 },
    }
  end,
}

local ball = {
  id = "hol_lv_ball", nameKey = "HOL_T_BALL", descKey = "HOL_T_BALL_D", icon = ICON_BALL,
  kind = "short", group = "none", remind = true, color = { 0.9, 0.45, 0.6 }, holiday = "love",
  settings = { { id = "meet", kind = "text", labelKey = "HOL_S_MEET", default = "" }, { id = "dress", kind = "text", labelKey = "HOL_S_DRESS", default = "" } },
  rules = function(e)
    local s = API.EventSettings(e)
    return {
      { icon = "clock", title = L.HOL_RB1_T, text = (s.meet and s.meet ~= "") and L.HOL_RB1:format(s.meet) or L.HOL_RB1_NONE },
      { icon = "info", title = L.HOL_RB2_T, text = (s.dress and s.dress ~= "") and L.HOL_RB2:format(s.dress) or L.HOL_RB2_NONE },
      { icon = "check", title = L.HOL_RB3_T, text = L.HOL_RB3 },
    }
  end,
}

for _, t in ipairs({ rally, meet, ball }) do
  table.insert(H.TYPES, t)
  H.TYPE[t.id] = t
end

table.insert(H.GACH, { id = "h_elders", nameKey = "HOL_GA_ELDERS", descKey = "HOL_GA_ELDERS_D", icon = ICON_RALLY, tiers = { 50, 200, 500 },
  stat = function(ctx, def, from, to)
    local out = {}
    for _, x in ipairs(ctx.events) do
      if x.type == "hol_lf_rally" and x.ts >= from and x.ts < to then
        for k, sc in pairs(x.ev.scores or {}) do
          local n = type(sc) == "table" and tonumber(sc.v) or 0
          if n > 0 then out[#out + 1] = { ts = x.ts, add = n, who = k } end
        end
      end
    end
    return out
  end })
