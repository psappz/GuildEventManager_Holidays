local ADDON, H = ...
-- Feast of Winter Veil (part 1 of the holiday module)
--
--   hol_wv_gifts   gift giving on 25.12. at the tree (always on)
--   hol_wv_santa   Secret Santa: drawn from the event id, the receiver confirms (always on)
--   hol_wv_snow    snowball fight: snowballs at signed-up members count (area pvp)
--   hol_wv_sduel   snowball duels: same snowballs, set time, most throws at the opponent wins (area pvp)
--                  (Crashin' Thrashin' Racer duels taken out 25.11.: see unused/Racer.lua)
--   hol_wv_greench hunt for the Greench (area pve)
local API = H.API
if not API then return end
local L = H.L
local MOD = H.MOD

local ICON_GIFT = "Interface\\Icons\\INV_Holiday_Christmas_Present_01"
local ICON_SANTA = "Interface\\Icons\\INV_Holiday_Christmas_Present_02"
local ICON_SNOW = "Interface\\Icons\\INV_Ammo_Snowball"
local ICON_SDUEL = "Interface\\Icons\\Spell_Frost_FrostBolt02"
local ICON_GREENCH = "Interface\\Icons\\INV_Holiday_Christmas_Wreath_01"
H.ICONS = { hol_wv_gifts = ICON_GIFT, hol_wv_santa = ICON_SANTA, hol_wv_snow = ICON_SNOW, hol_wv_sduel = ICON_SDUEL, hol_wv_greench = ICON_GREENCH }

local SNOWBALL = { [21343] = true }   -- spell "Snowball" (item 17202)

local function num(id, labelKey, default, max)
  return { id = id, kind = "number", labelKey = labelKey, default = default, min = 0, max = max or 500 }
end

-- default start: a day of Winter Veil at a realm time
local function wvDay(month, day, h, m)
  local hol = API.Holiday("winterveil")
  local y = hol and tonumber(date("%Y", hol.start)) or tonumber(date("%Y"))
  if month < 12 then y = y + 1 end
  return API.RealmTime(y, month, day, h, m)
end
H.WvDay = wvDay

---------------------------------------------------------------------------
-- Secret Santa: pairs from the event id
---------------------------------------------------------------------------
-- who takes part in the draw: signed up before the start
function H.SantaPool(e)
  local out = {}
  for _, s in ipairs(API.GetSignups(e) or {}) do
    if (s.st == "in" or s.st == "late") and (s.t or 0) <= (e.start or 0) then out[#out + 1] = s.key end
  end
  table.sort(out)
  return out
end

-- giver -> receiver (nil before the start or with fewer than 3)
function H.SantaPairs(e)
  if not e or API.Now() < (e.start or 0) then return nil end
  local pool = H.SantaPool(e)
  if #pool < 3 then return nil end
  local ring = H.Shuffle(pool, H.Hash(e.id))
  local out = {}
  for i, k in ipairs(ring) do out[k] = ring[i % #ring + 1] end   -- a ring: nobody draws himself
  return out
end

function H.SantaGiverOf(e, receiver)
  for g, r in pairs(H.SantaPairs(e) or {}) do if r == receiver then return g end end
  return nil
end

-- the receiver says: my gift has arrived (his own score 1)
function H.SantaReceived(e)
  if not API.ContestRunning(e) then return false end
  return API.SetScore(e, 1)
end

-- at the end the leader's client proposes the GP for every giver whose gift arrived
API.On("CONTEST_END", function(e)
  if not e or e.type ~= "hol_wv_santa" or not API.CanManage(e) then return end
  local gp = tonumber(API.EventSettings(e).giverGP) or 0
  if gp <= 0 then return end
  for _, s in ipairs(API.Standings(e)) do
    if (s.value or 0) >= 1 then
      local giver = H.SantaGiverOf(e, s.key)
      if giver then API.SuggestBonus(e, giver, gp, "HOL_BONUS_GIFT") end
    end
  end
end)

---------------------------------------------------------------------------
-- Snowball fight: own snowballs at signed-up members
---------------------------------------------------------------------------
local function isSnowball(spell)
  if SNOWBALL[spell] then return true end
  local name
  if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, spell); if ok then name = n end end
  if not name and GetSpellInfo then local ok, n = pcall(GetSpellInfo, spell); if ok then name = n end end
  return type(name) == "string" and name:lower() == (L.HOL_SNOWBALL_SPELL or "snowball"):lower()
end
H.IsSnowball = isSnowball

-- the last casts with a target (for /gem debug holiday: is the target readable on Forever?)
local function logCast(x)
  local s = H.Store()
  s.casts = s.casts or {}
  if #s.casts >= 20 then table.remove(s.casts, 1) end
  s.casts[#s.casts + 1] = { at = x.at, spell = x.spell, target = x.target or "–" }
end

API.OnGame("spellcast", function(x)
  if isSnowball(x.spell) then logCast(x) end
  if not (x.target and isSnowball(x.spell)) then return end
  local key = API.MemberKey(x.target)
  if not key or key == H.Me() then return end
  for _, e in ipairs(H.MyRunning("hol_wv_snow")) do
    local s = API.EventSettings(e)
    local ok = true
    if s.who ~= "guild" then ok = API.IsSigned(e, key) end
    if ok then
      -- the same target counts again only after a few seconds (no machine gun)
      H.lastSnow = H.lastSnow or {}
      local k = e.id .. key
      -- same snowballs for everybody (26.11.): at most `balls` throws count (0 = no limit)
      local max = tonumber(s.balls) or 0
      local mine = e.scores and e.scores[H.Me()] and tonumber(e.scores[H.Me()].v) or 0
      if (max <= 0 or mine < max) and (not H.lastSnow[k] or (x.at or 0) - H.lastSnow[k] >= (tonumber(s.gap) or 5)) then
        H.lastSnow[k] = x.at or 0
        API.AddScore(e, 1)
      end
    end
  end
end, MOD)

---------------------------------------------------------------------------
-- Duels by hand (fallback): one reports, the other confirms
---------------------------------------------------------------------------
-- If the addon cannot follow a duel (no combat log on Forever, target
-- unreadable), either side reports the result; the other one confirms it, or
-- an event leader does. Only the winner's own client counts the win.
local function duels()
  local s = H.Store()
  s.duels = s.duels or {}
  return s.duels
end
H.Duels = duels

-- confirmed wins of w against l in an event
local function winsAgainst(evId, w, l)
  local n = 0
  for _, d in pairs(duels()) do if d.ev == evId and d.ok and d.w == w and d.l == l then n = n + 1 end end
  return n
end

-- count my confirmed, not yet counted wins
local function countMine()
  local me = H.Me()
  for id, d in pairs(duels()) do
    if d.ok and not d.counted and d.w == me then
      local e = API.GetEvent(d.ev)
      if e and API.ContestRunning(e) then
        local max = tonumber(API.EventSettings(e).maxSame) or 0
        if max <= 0 or winsAgainst(d.ev, d.w, d.l) <= max then API.AddScore(e, 1) end
        d.counted = true
      elseif e and API.ContestEnded(e) then
        d.counted = true    -- too late
      end
    end
  end
end
H.CountMine = countMine

function H.ReportDuel(e, opponent, won)
  local me = H.Me()
  if not (e and opponent and opponent ~= me) then return false end
  if not API.ContestRunning(e) then API.Print(L.HOL_DUEL_NOT_RUNNING); return false end
  if not API.IsSigned(e, opponent) then API.Print(L.HOL_DUEL_NOT_SIGNED:format(API.DisplayName(opponent))); return false end
  local d = { ev = e.id, w = won and me or opponent, l = won and opponent or me, by = me, at = API.Now() }
  local id = me .. ":" .. d.at
  duels()[id] = d
  API.Send(MOD, "DUEL", { id = id, ev = d.ev, w = d.w, l = d.l, at = d.at })
  API.Print(L.HOL_DUEL_SENT:format(API.DisplayName(opponent)))
  API.Refresh()
  return true
end

function H.AnswerDuel(id, yes)
  local d = duels()[id]
  if not d then return end
  if yes then
    d.ok = true
    API.Send(MOD, "DUELOK", { id = id, ev = d.ev, w = d.w, l = d.l, at = d.at, by = d.by })
    countMine()
  else
    duels()[id] = nil
    API.Send(MOD, "DUELNO", { id = id })
  end
  API.Refresh()
end

-- duels waiting for me: the opponent reported, or (leaders) any open duel
function H.PendingFor(e)
  local me, out = H.Me(), {}
  local lead = e and API.CanManage(e)
  for id, d in pairs(duels()) do
    if not d.ok and (not e or d.ev == e.id) and d.by ~= me and ((d.w == me or d.l == me) or lead) then
      out[#out + 1] = { id = id, d = d }
    end
  end
  table.sort(out, function(a, b) return (a.d.at or 0) < (b.d.at or 0) end)
  return out
end

-- my own reports that wait for the other driver
function H.MyOpenReports(e)
  local me, out = H.Me(), {}
  for id, d in pairs(duels()) do
    if not d.ok and d.by == me and (not e or d.ev == e.id) then out[#out + 1] = { id = id, d = d } end
  end
  return out
end

local function clean(data)
  if type(data) ~= "table" or type(data.id) ~= "string" or type(data.ev) ~= "string" then return nil end
  if type(data.w) ~= "string" or type(data.l) ~= "string" or data.w == data.l then return nil end
  return data
end

API.Listen(MOD, "DUEL", function(data, from)
  data = clean(data)
  if not data or not from then return end
  if from ~= data.w and from ~= data.l then return end          -- only a driver reports
  local e = API.GetEvent(data.ev)
  if not e or e.type ~= "hol_wv_sduel" then return end
  if duels()[data.id] then return end
  duels()[data.id] = { ev = data.ev, w = data.w, l = data.l, by = from, at = tonumber(data.at) or API.Now() }
  local me = H.Me()
  if (data.w == me or data.l == me) and from ~= me then
    local text = data.w == me and L.HOL_DUEL_Q_WON:format(API.DisplayName(from)) or L.HOL_DUEL_Q_LOST:format(API.DisplayName(from))
    -- yes / no / later (open duels stay on the holiday page)
    API.Widgets.Dialog({ text = text, accept = L.HOL_DUEL_YES, alt = L.HOL_DUEL_NO, cancel = L.HOL_DUEL_LATER,
      onAccept = function() H.AnswerDuel(data.id, true) end, onAlt = function() H.AnswerDuel(data.id, false) end })
  end
  API.Refresh()
end)

API.Listen(MOD, "DUELOK", function(data, from)
  data = clean(data)
  if not data or not from then return end
  local e = API.GetEvent(data.ev)
  if not e then return end
  local d = duels()[data.id] or { ev = data.ev, w = data.w, l = data.l, by = data.by, at = tonumber(data.at) or API.Now() }
  -- confirmed by the other driver, or by an event leader
  local other = (d.by == d.w) and d.l or d.w
  if from ~= other and not API.CanManage(e, from) then return end
  d.ok = true
  duels()[data.id] = d
  countMine()
  API.Refresh()
end)

API.Listen(MOD, "DUELNO", function(data, from)
  local d = type(data) == "table" and type(data.id) == "string" and duels()[data.id]
  if not d then return end
  local e = API.GetEvent(d.ev)
  if from ~= d.w and from ~= d.l and not (e and API.CanManage(e, from)) then return end
  duels()[data.id] = nil
  if d.by == H.Me() then API.Print(L.HOL_DUEL_DENIED:format(API.DisplayName(from))) end
  API.Refresh()
end)

-- after a reload: count what was confirmed meanwhile
API.Schedule("gemHolCount", 5, function() countMine() end)

---------------------------------------------------------------------------
-- Snowball duels (26.11.): a snowball does no damage and never misses –
-- every throw hits. So a duel runs for a set time, both start with the same
-- number of snowballs (only that many throws count), and whoever has thrown
-- more at the opponent when the time is up wins. Fun where walls and corners
-- break the line of sight, e.g. in a city. Every client counts only its own
-- throws at the opponent (cast succeeded, target = opponent) and sends its
-- count at the end. Same count: a draw.
---------------------------------------------------------------------------
local live = {}   -- duel id -> { ev, a, opp, state = "ask"|"on"|"done", startAt, secs, balls, hits, mine, theirs }
H.Live = live
local COUNTDOWN = 5

function H.MyLive()
  for id, x in pairs(live) do if x.state == "ask" or x.state == "on" then return id, x end end
  return nil
end

-- seconds left (negative before the start)
function H.DuelLeft(x)
  if not x or not x.startAt then return nil end
  return x.startAt + x.secs - API.Now()
end

local function record(id, x, winner, loser)
  x.state = "done"
  duels()[id] = { ev = x.ev, w = winner, l = loser, by = x.a, at = API.Now(), ok = true, auto = true }
  if winner == H.Me() then API.Alert(L.HOL_AUTO_WON:format(API.DisplayName(loser), x.mine or 0, x.theirs or 0))
  else API.Print(L.HOL_AUTO_LOST:format(API.DisplayName(winner), x.theirs or 0, x.mine or 0)) end
  countMine()
  API.Refresh()
end

local function decide(id)
  local x = live[id]
  if not x or x.state ~= "on" then return end
  local me = H.Me()
  if x.mine == nil or x.theirs == nil then
    x.state = "done"
    API.Print(L.HOL_AUTO_NOCOUNT:format(API.DisplayName(x.opp)))
  elseif x.mine > x.theirs then record(id, x, me, x.opp)
  elseif x.theirs > x.mine then record(id, x, x.opp, me)
  else
    x.state = "done"
    API.Print(L.HOL_AUTO_TIE:format(API.DisplayName(x.opp), x.mine))
  end
  API.Refresh()
end

-- time is up: send the own count, wait a moment for the opponent's
local function timeUp(id)
  local x = live[id]
  if not x or x.state ~= "on" then return end
  x.mine = x.hits
  API.Send(MOD, "SCOUNT", { id = id, n = x.hits })
  if x.theirs ~= nil then decide(id)
  else API.Schedule("gemSDuel" .. id, 10, function() decide(id) end) end
end

local function start(id, startAt)
  local x = live[id]
  if not x then return end
  x.state, x.startAt, x.hits = "on", startAt, 0
  local wait = math.max(0, startAt - API.Now())
  API.Alert(L.HOL_AUTO_GO:format(API.DisplayName(x.opp), x.secs, x.balls, wait))
  API.Schedule("gemSDuelGo" .. id, wait, function() API.Alert(L.HOL_AUTO_NOW) end)
  API.Schedule("gemSDuelEnd" .. id, wait + x.secs + 1, function() timeUp(id) end)
  API.Refresh()
end

-- own snowballs at the opponent while the duel runs (at most `balls`)
API.OnGame("spellcast", function(c)
  if not isSnowball(c.spell) then return end
  local now = c.at or API.Now()
  for _, d in pairs(live) do
    if d.state == "on" and d.mine == nil and now >= d.startAt and now <= d.startAt + d.secs then
      if not c.target then
        if not d.warned then d.warned = true; API.Print(L.HOL_AUTO_UNKNOWN) end
      elseif API.MemberKey(c.target) == d.opp and d.hits < d.balls then
        d.hits = d.hits + 1
        API.Refresh()
      end
    end
  end
end, MOD)

local function settingsOf(e)
  local s = API.EventSettings(e)
  return math.max(10, tonumber(s.secs) or 60), math.max(1, tonumber(s.balls) or 20)
end

function H.Challenge(e, opponent)
  local me = H.Me()
  if not (e and opponent and opponent ~= me) then return false end
  if not API.ContestRunning(e) then API.Print(L.HOL_DUEL_NOT_RUNNING); return false end
  if not API.IsSigned(e, opponent) then API.Print(L.HOL_DUEL_NOT_SIGNED:format(API.DisplayName(opponent))); return false end
  local secs, balls = settingsOf(e)
  if (API.ItemCount(17202) or 0) < balls then API.Print(L.HOL_AUTO_FEW:format(balls)); return false end
  local id = me .. ":c" .. API.Now()
  live[id] = { ev = e.id, a = me, opp = opponent, state = "ask", secs = secs, balls = balls, hits = 0 }
  API.Send(MOD, "CHAL", { id = id, ev = e.id, to = opponent })
  API.Print(L.HOL_AUTO_SENT:format(API.DisplayName(opponent)))
  API.Refresh()
  return true
end

API.Listen(MOD, "CHAL", function(data, from)
  if type(data) ~= "table" or type(data.id) ~= "string" or data.to ~= H.Me() or not from then return end
  local e = API.GetEvent(data.ev)
  if not e or e.type ~= "hol_wv_sduel" or not API.ContestRunning(e) or not API.IsSigned(e) then return end
  local secs, balls = settingsOf(e)
  live[data.id] = { ev = data.ev, a = from, opp = from, state = "ask", secs = secs, balls = balls, hits = 0 }
  API.Widgets.Dialog({ text = L.HOL_AUTO_Q:format(API.DisplayName(from), secs, balls), accept = L.HOL_AUTO_ACCEPT, cancel = L.HOL_DUEL_NO,
    onAccept = function()
      if (API.ItemCount(17202) or 0) < balls then
        API.Print(L.HOL_AUTO_FEW:format(balls))
        API.Send(MOD, "CHALNO", { id = data.id })
        live[data.id] = nil
        return
      end
      -- both start at the same realm second, after a short countdown
      local at = API.Now() + COUNTDOWN
      API.Send(MOD, "CHALOK", { id = data.id, at = at })
      start(data.id, at)
    end })
end)

API.Listen(MOD, "CHALOK", function(data, from)
  local x = type(data) == "table" and live[data.id]
  if not (x and x.state == "ask" and from == x.opp) then return end
  local at = tonumber(data.at) or (API.Now() + COUNTDOWN)
  if at > API.Now() + 30 then at = API.Now() + COUNTDOWN end
  start(data.id, at)
end)

API.Listen(MOD, "CHALNO", function(data, from)
  local x = type(data) == "table" and live[data.id]
  if x and from == x.opp then
    live[data.id] = nil
    API.Print(L.HOL_AUTO_DECLINED:format(API.DisplayName(from)))
    API.Refresh()
  end
end)

-- the opponent's count at the end
API.Listen(MOD, "SCOUNT", function(data, from)
  local x = type(data) == "table" and live[data.id]
  if not x or from ~= x.opp or x.state ~= "on" then return end
  x.theirs = math.max(0, math.min(x.balls, tonumber(data.n) or 0))
  if x.mine ~= nil then decide(data.id) end
end)

---------------------------------------------------------------------------
-- Sign-up checks
---------------------------------------------------------------------------
local function canSignUpSanta(e, key)
  if API.Now() >= (e.start or 0) then return false, L.HOL_SANTA_CLOSED end
  return true
end

local function canSignUpSnow(e, key)
  if key and key ~= H.Me() then return true end
  local have = API.ItemCount(17202) or 0
  local need = math.max(1, tonumber(API.EventSettings(e).balls) or 1)
  if have < 1 then return true, nil, { L.HOL_SNOW_NONE } end
  if have < need then return true, nil, { L.HOL_AUTO_FEW:format(need) } end
  return true
end

---------------------------------------------------------------------------
-- Event types
---------------------------------------------------------------------------
local gifts = {
  id = "hol_wv_gifts", nameKey = "HOL_T_GIFTS", descKey = "HOL_T_GIFTS_D", icon = ICON_GIFT,
  kind = "short", group = "none", remind = true, color = { 0.8, 0.25, 0.25 }, holiday = "winterveil",
  settings = { { id = "meet", kind = "text", labelKey = "HOL_S_MEET", default = "" } },
  reminders = { { before = 30 * 60, textKey = "HOL_REMIND_GIFTS", checklist = { "HOL_CL_GIFTS_BAG", "HOL_CL_GIFTS_OUTFIT" } } },
  rules = function(e)
    local s = API.EventSettings(e)
    local where = (s.meet and s.meet ~= "") and s.meet or API.Word("HOL_TREE")
    return {
      { icon = "clock", title = L.HOL_RG1_T, text = L.HOL_RG1:format(where) },
      { icon = "check", title = L.HOL_RG2_T, text = L.HOL_RG2 },
      { icon = "info", title = L.HOL_RG3_T, text = L.HOL_RG3 },
    }
  end,
}

local santa = {
  id = "hol_wv_santa", nameKey = "HOL_T_SANTA", descKey = "HOL_T_SANTA_D", icon = ICON_SANTA,
  kind = "multiday", group = "none", remind = true, color = { 0.85, 0.65, 0.2 }, holiday = "winterveil",
  settings = { num("budget", "HOL_S_BUDGET", 10, 1000), num("giverGP", "HOL_S_GIVERGP", 10) },
  canSignUp = canSignUpSanta,
  contest = { rank = "high", ties = "shared", places = { 0, 0, 0 }, format = function(v) return v >= 1 and L.HOL_SANTA_GOT or "–" end },
  rules = function(e)
    local s = API.EventSettings(e)
    return {
      { icon = "group", title = L.HOL_RS1_T, text = L.HOL_RS1 },
      { icon = "info", title = L.HOL_RS2_T, text = L.HOL_RS2:format(s.budget or 0) },
      { icon = "check", title = L.HOL_RS3_T, text = L.HOL_RS3 },
      { icon = "coin", title = L.HOL_RS4_T, text = L.HOL_RS4:format(s.giverGP or 0) },
    }
  end,
}

local snow = {
  id = "hol_wv_snow", nameKey = "HOL_T_SNOW", descKey = "HOL_T_SNOW_D", icon = ICON_SNOW, area = "pvp",
  kind = "short", group = "none", remind = true, color = { 0.55, 0.75, 0.95 }, holiday = "winterveil",
  settings = {
    { id = "who", kind = "choice", labelKey = "HOL_S_WHO", default = "signed", options = { { "signed", "HOL_S_WHO_SIGNED" }, { "guild", "HOL_S_WHO_GUILD" } } },
    num("balls", "HOL_S_BALLS_FIGHT", 0, 500),
    num("gap", "HOL_S_GAP", 5, 60),
    num("gp1", "HOL_S_GP1", 30), num("gp2", "HOL_S_GP2", 20), num("gp3", "HOL_S_GP3", 10),
  },
  canSignUp = canSignUpSnow,
  contest = {
    rank = "high", ties = "shared",
    places = function(e) local s = API.EventSettings(e); return { tonumber(s.gp1) or 0, tonumber(s.gp2) or 0, tonumber(s.gp3) or 0 } end,
    format = function(v) return L.HOL_HITS:format(v) end,
  },
  reminders = { { before = 30 * 60, textKey = "HOL_REMIND_SNOW", checklist = { "HOL_CL_SNOW_BALLS", "HOL_CL_SNOW_PLACE" } } },
  rules = function(e)
    local s = API.EventSettings(e)
    return {
      { icon = "info", title = L.HOL_RN1_T, text = L.HOL_RN1 },
      { icon = "sword", title = L.HOL_RN2_T, text = (s.who == "guild" and L.HOL_RN2_GUILD or L.HOL_RN2_SIGNED):format(s.gap or 5)
        .. ((tonumber(s.balls) or 0) > 0 and (" " .. L.HOL_RN2_BALLS:format(s.balls)) or "") },
      { icon = "trophy", title = L.HOL_RN3_T, text = L.HOL_RN3:format(s.gp1 or 0, s.gp2 or 0, s.gp3 or 0) },
      { icon = "warning", title = L.HOL_RN4_T, text = L.HOL_RN4 },
    }
  end,
}

local sduel = {
  id = "hol_wv_sduel", nameKey = "HOL_T_SDUEL", descKey = "HOL_T_SDUEL_D", icon = ICON_SDUEL, area = "pvp",
  kind = "short", group = "none", remind = true, color = { 0.4, 0.6, 0.95 }, holiday = "winterveil",
  settings = { num("secs", "HOL_S_SECS", 60, 600), num("balls", "HOL_S_BALLS", 20, 200),
    { id = "meet", kind = "text", labelKey = "HOL_S_MEET", default = "" }, num("maxSame", "HOL_S_MAXSAME", 3, 20),
    num("gp1", "HOL_S_GP1", 30), num("gp2", "HOL_S_GP2", 20), num("gp3", "HOL_S_GP3", 10) },
  canSignUp = canSignUpSnow,
  contest = {
    rank = "high", ties = "shared",
    places = function(e) local s = API.EventSettings(e); return { tonumber(s.gp1) or 0, tonumber(s.gp2) or 0, tonumber(s.gp3) or 0 } end,
    format = function(v) return L.HOL_WINS:format(v) end,
  },
  reminders = { { before = 30 * 60, textKey = "HOL_REMIND_SDUEL", checklist = { "HOL_CL_SNOW_BALLS", "HOL_CL_SNOW_PLACE" } } },
  rules = function(e)
    local s = API.EventSettings(e)
    return {
      { icon = "info", title = L.HOL_RD1_T, text = L.HOL_RD1:format(s.secs or 60, s.balls or 20) },
      { icon = "sword", title = L.HOL_RD2_T, text = L.HOL_RD2 },
      { icon = "group", title = L.HOL_RD5_T, text = (s.meet and s.meet ~= "") and L.HOL_RD5:format(s.meet) or L.HOL_RD5_NONE },
      { icon = "check", title = L.HOL_RD3_T, text = L.HOL_RD3 },
      { icon = "trophy", title = L.HOL_RD4_T, text = L.HOL_RD4:format(s.gp1 or 0, s.gp2 or 0, s.gp3 or 0, s.maxSame or 0) },
    }
  end,
}

local greench = {
  id = "hol_wv_greench", nameKey = "HOL_T_GREENCH", descKey = "HOL_T_GREENCH_D", icon = ICON_GREENCH, area = "pve",
  kind = "short", group = "raid", remind = true, color = { 0.35, 0.7, 0.35 }, holiday = "winterveil",
  settings = { { id = "meet", kind = "text", labelKey = "HOL_S_MEET", default = "" } },
  reminders = { { before = 30 * 60, textKey = "HOL_REMIND_GREENCH", checklist = { "HOL_CL_GREENCH_REPAIR", "HOL_CL_GREENCH_GROUP" } } },
  rules = function(e)
    local s = API.EventSettings(e)
    return {
      { icon = "group", title = L.HOL_RE1_T, text = L.HOL_RE1 },
      { icon = "clock", title = L.HOL_RE2_T, text = (s.meet and s.meet ~= "") and L.HOL_RE2:format(s.meet) or L.HOL_RE2_NONE },
      { icon = "coin", title = L.HOL_RE3_T, text = L.HOL_RE3 },
    }
  end,
}

H.TYPES = { gifts, santa, snow, sduel, greench }
H.TYPE = { hol_wv_gifts = gifts, hol_wv_santa = santa, hol_wv_snow = snow, hol_wv_sduel = sduel, hol_wv_greench = greench }

-- presets for "new event": realm time on a day of the feast
function H.NewFields(typeId)
  local now = API.Now()
  if typeId == "hol_wv_gifts" then
    local t = wvDay(12, 25, 20, 0); if t < now then t = API.NextServerTime(nil, "20:00") end
    return { start = t, finish = t + 2 * 3600 }
  elseif typeId == "hol_wv_santa" then
    local hol = API.Holiday("winterveil")
    local s = math.max(now + 3600, hol and hol.start or now)
    s = s - s % 3600
    return { start = s, finish = math.max(s + 86400, hol and hol.finish or s + 7 * 86400) }
  end
  local t = API.NextServerTime(nil, "20:00")
  return { start = t, finish = t + 2 * 3600 }
end

---------------------------------------------------------------------------
-- Guild achievements of the module (counted from finished events)
---------------------------------------------------------------------------
local function scoreEntries(ctx, typeId, from, to, fn)
  local out = {}
  for _, x in ipairs(ctx.events) do
    if x.type == typeId and x.ts >= from and x.ts < to then
      for k, sc in pairs(x.ev.scores or {}) do
        local add = type(sc) == "table" and fn(sc) or 0
        if add > 0 then out[#out + 1] = { ts = x.ts, add = add, who = k } end
      end
    end
  end
  table.sort(out, function(a, b) return a.ts < b.ts end)
  return out
end

H.GACH = {
  { id = "h_feast", nameKey = "HOL_GA_FEAST", descKey = "HOL_GA_FEAST_D", icon = ICON_GIFT, tiers = { 10, 25, 50 },
    -- members at gift giving, summed over the years
    stat = function(ctx, def, from, to)
      local out = {}
      for _, x in ipairs(ctx.events) do
        if x.type == "hol_wv_gifts" and x.ts >= from and x.ts < to then
          for k in pairs(x.att or {}) do out[#out + 1] = { ts = x.ts, add = 1, who = k } end
        end
      end
      return out
    end },
  { id = "h_santa", nameKey = "HOL_GA_SANTA", descKey = "HOL_GA_SANTA_D", icon = ICON_SANTA, tiers = { 5, 15, 40 },
    -- gifts that arrived (the receiver confirmed)
    stat = function(ctx, def, from, to)
      return scoreEntries(ctx, "hol_wv_santa", from, to, function(sc) return (tonumber(sc.v) or 0) >= 1 and 1 or 0 end)
    end },
  { id = "h_snow", nameKey = "HOL_GA_SNOW", descKey = "HOL_GA_SNOW_D", icon = ICON_SNOW, tiers = { 100, 500, 2000 },
    -- snowballs in snowball fights
    stat = function(ctx, def, from, to)
      return scoreEntries(ctx, "hol_wv_snow", from, to, function(sc) return math.max(0, tonumber(sc.v) or 0) end)
    end },
  { id = "h_duel", nameKey = "HOL_GA_DUEL", descKey = "HOL_GA_DUEL_D", icon = ICON_SDUEL, tiers = { 10, 30, 100 },
    -- snowball duels won
    stat = function(ctx, def, from, to)
      return scoreEntries(ctx, "hol_wv_sduel", from, to, function(sc) return math.max(0, tonumber(sc.v) or 0) end)
    end },
}

-- (the module is registered in Register.lua, after all holidays added their types)

-- /gem debug holiday: status of Winter Veil, areas and the last snowballs (probe)
API.AddDebugCommand("holiday", function()
  local hol = API.Holiday("winterveil")
  if hol then
    API.Print(L.HOL_CMD_WV:format(API.FormatTime(hol.start, "date"), API.FormatTime(hol.finish, "date"), hol.active and L.HOL_RUNNING or L.HOL_NOT_RUNNING))
  end
  API.Print(L.HOL_CMD_AREAS:format(API.AreaUnlocked(MOD, "pvp") and L.HOL_ON or L.HOL_OFF, API.AreaUnlocked(MOD, "pve") and L.HOL_ON or L.HOL_OFF))
  local casts = H.Store().casts or {}
  API.Print(L.HOL_CMD_CASTS:format(#casts))
  for _, c in ipairs(casts) do API.Print("  " .. API.FormatTime(c.at, "time") .. "  " .. tostring(c.spell) .. " -> " .. tostring(c.target)) end
end)

-- probe: what Forever gives for the feast
API.AddProbe("holidays", function()
  local out = {}
  out[#out + 1] = { "C_Calendar", C_Calendar and "yes" or "no" }
  if C_Calendar and C_Calendar.GetNumDayEvents then
    local ok, n = pcall(C_Calendar.GetNumDayEvents, 0, 1)
    out[#out + 1] = { "calendar events today", ok and tostring(n) or "error" }
  end
  out[#out + 1] = { "realm date", (function() local d = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime(); return d and (d.year .. "-" .. d.month .. "-" .. d.monthDay .. " " .. d.hour .. ":" .. d.minute) or "?" end)() }
  out[#out + 1] = { "snowballs in bags", tostring(API.ItemCount(17202)) }
  local casts = H.Store().casts or {}
  local last = casts[#casts]
  out[#out + 1] = { "last snowball target", last and tostring(last.target) or "(none thrown yet)" }
  return out
end)
