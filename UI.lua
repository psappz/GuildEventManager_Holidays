local ADDON, H = ...
-- Sidebar page "Holidays": the feast, areas, new events, Secret Santa and
-- snowball duels
local API = H.API
if not API then return end
local L = H.L
local W = API.Widgets
local MOD = H.MOD

local function upcoming()
  local now = API.Now()
  local out = API.GetEvents(function(e)
    if not H.TYPE[e.type] or e.status == "cancelled" or e.status == "done" then return false end
    return API.ContestRunning(e) or (e.finish or e.start or 0) >= now
  end)
  table.sort(out, function(a, b) return (a.start or 0) < (b.start or 0) end)
  return out
end
H.Upcoming = upcoming

local function statusText(e)
  if API.ContestRunning(e) or e.status == "running" then return "|cff6fbf73" .. L.HOL_P_LIVE .. "|r" end
  local st = API.SignupStatus(e)
  if st then return L["ST_" .. st] or st end
  return "|cff9a8f80" .. L.HOME_NOT_SIGNED .. "|r"
end

local function eventRow(parent)
  local th = API.Theme()
  local r = CreateFrame("Button", nil, parent, "BackdropTemplate")
  r:SetHeight(28)
  W.Paint(r, { th.panel[1], th.panel[2], th.panel[3], 0.6 }, th.line)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 5, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.when = W.Text(r, 11, "title"); r.when:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.when:SetWidth(150)
  r.name = W.Text(r, 12, "text"); r.name:SetPoint("LEFT", r.when, "RIGHT", 6, 0)
  r.st = W.Text(r, 11, "muted"); r.st:SetPoint("RIGHT", -8, 0); r.st:SetJustifyH("RIGHT")
  r.name:SetPoint("RIGHT", r.st, "LEFT", -8, 0); r.name:SetWordWrap(false)
  r:SetScript("OnEnter", function(self) self:SetBackdropColor(th.panel2[1], th.panel2[2], th.panel2[3], 1) end)
  r:SetScript("OnLeave", function(self) self:SetBackdropColor(th.panel[1], th.panel[2], th.panel[3], 0.6) end)
  r:SetScript("OnClick", function(self) if self.ev then API.OpenEvent(self.ev) end end)
  return r
end

-- a line with text and up to two buttons (Secret Santa, duels)
local function actionRow(parent)
  local r = CreateFrame("Frame", nil, parent)
  r:SetHeight(24)
  r.text = W.Text(r, 11, "text"); r.text:SetPoint("LEFT", 4, 0)
  r.b1 = W.Button(r, "", true, 20); r.b1:SetPoint("RIGHT", 0, 0)
  r.b2 = W.Button(r, "", false, 20); r.b2:SetPoint("RIGHT", r.b1, "LEFT", -6, 0)
  r.text:SetPoint("RIGHT", r.b2, "LEFT", -8, 0); r.text:SetWordWrap(false)
  r.b1:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
  r.b2:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
  return r
end

local function setBtn(b, text, fn)
  if not text then b:Hide(); b.fn = nil; return end
  if W.SetLabel then W.SetLabel(b, text) elseif b.label then b.label:SetText(text) end
  b:SetWidth(math.max(70, (b.label and b.label:GetStringWidth() or 60) + 20))
  b.fn = fn
  b:Show()
end

function H.MoveDialog(id)
  local hol = API.Holiday(id)
  if not hol then return end
  local cur = date("%d.%m.", hol.start) .. " – " .. date("%d.%m.", hol.finish)
  W.Dialog({ text = L.HOL_P_MOVE_Q2:format(hol.name), edit = true, editText = cur, accept = L.HOL_P_MOVE_OK, alt = L.HOL_P_MOVE_RESET,
    onAlt = function() API.SetHolidayDates(id, nil, nil) end,
    onAccept = function(text)
      local d1, m1, d2, m2 = tostring(text or ""):match("(%d+)%.(%d+)%.?%s*[%-–]%s*(%d+)%.(%d+)")
      d1, m1, d2, m2 = tonumber(d1), tonumber(m1), tonumber(d2), tonumber(m2)
      if not (d1 and m1 and d2 and m2) or m1 > 12 or m2 > 12 or d1 > 31 or d2 > 31 or m1 < 1 or m2 < 1 or d1 < 1 or d2 < 1 then
        API.Print(L.HOL_P_MOVE_BAD); return
      end
      API.SetHolidayDates(id, { m1, d1 }, { m2, d2 })
    end })
end

local function build(p)
  p.head = API.Section(p, L.HOL_MOD)
  p.head:SetPoint("TOPLEFT", 0, -4)
  p.status = W.Text(p, 11, "text"); p.status:SetSpacing(4)
  -- one line per holiday; the guild leadership moves its dates (WoW Forever may use others)
  p.hols = W.Pool(p, function(parent)
    local r = CreateFrame("Frame", nil, parent); r:SetHeight(22)
    r.text = W.Text(r, 11, "text"); r.text:SetPoint("LEFT", 4, 0)
    r.move = W.Button(r, L.HOL_P_MOVE, false, 20); r.move:SetWidth(110); r.move:SetPoint("RIGHT", 0, 0)
    r.text:SetPoint("RIGHT", r.move, "LEFT", -8, 0); r.text:SetWordWrap(false)
    r.move:SetScript("OnClick", function(self) H.MoveDialog(self.hol) end)
    return r
  end)
  p.areas = W.Text(p, 10, "muted")
  p.unlockPvp = W.Button(p, "", false, 20)
  p.unlockPvp:SetScript("OnClick", function() API.SetAreaUnlocked(MOD, "pvp", not API.AreaUnlocked(MOD, "pvp")) end)
  p.unlockPve = W.Button(p, "", false, 20)
  p.unlockPve:SetScript("OnClick", function() API.SetAreaUnlocked(MOD, "pve", not API.AreaUnlocked(MOD, "pve")) end)
  p.newBtns = {}
  for i, t in ipairs(H.TYPES) do
    local b = W.Button(p, "+ " .. L[t.nameKey], i == 1, 22)
    b:SetWidth(math.max(90, (b.label and b.label:GetStringWidth() or 80) + 20))
    b.type = t.id
    b:SetScript("OnClick", function(self) API.NewEvent(self.type, H.NewFields(self.type)) end)
    p.newBtns[i] = b
  end
  p.next = API.Section(p, L.HOL_P_NEXT)
  p.rows = W.Pool(p, eventRow)
  p.none = W.Text(p, 11, "muted")
  p.santa = API.Section(p, L.HOL_P_SANTA)
  p.duel = API.Section(p, L.HOL_P_SDUEL)
  p.acts = W.Pool(p, actionRow)
  p.drop = W.Dropdown(p, 160, function()
    local o = {}
    local e = p.duelEv
    for _, k in ipairs(e and H.Participants(e) or {}) do if k ~= H.Me() then o[#o + 1] = { k, API.DisplayName(k) } end end
    return o
  end, function() return p.opponent end, function(v) p.opponent = v end)
  p.chal = W.Button(p, L.HOL_AUTO_BTN, true, 22)
  p.chal:SetScript("OnClick", function() if p.duelEv and p.opponent then H.Challenge(p.duelEv, p.opponent) end end)
  p.won = W.Button(p, L.HOL_DUEL_WON, false, 22)
  p.won:SetScript("OnClick", function() if p.duelEv and p.opponent then H.ReportDuel(p.duelEv, p.opponent, true) end end)
  p.lost = W.Button(p, L.HOL_DUEL_LOST, false, 22)
  p.lost:SetScript("OnClick", function() if p.duelEv and p.opponent then H.ReportDuel(p.duelEv, p.opponent, false) end end)
  p.duelHint = W.Text(p, 10, "muted")
end

local function refresh(p)
  local y = -26
  local mgr = API.IsManager()
  for i, id in ipairs(H.HOLIDAYS) do
    local hol = API.Holiday(id)
    local r = p.hols:Get(i)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    local txt = "–"
    if hol then
      local span = API.FormatTime(hol.start, "date") .. " – " .. API.FormatTime(hol.finish, "date")
      txt = (hol.active and "|cff6fbf73" or "|cffd4af37") .. hol.name .. "|r  " .. (hol.active and L.HOL_P_RUNNING or L.HOL_P_COMING):format(span, hol.days)
      if hol.moved then txt = txt .. "  |cff9a8f80(" .. L.HOL_P_MOVED .. ")|r" end
    end
    r.text:SetText(txt)
    r.move.hol = id
    r.move:SetShown(mgr and true or false)
    y = y - 24
  end
  p.hols:HideFrom(#H.HOLIDAYS + 1)
  y = y - 4

  -- areas: everybody sees the state, the guild master switches
  local pvp, pve = API.AreaUnlocked(MOD, "pvp"), API.AreaUnlocked(MOD, "pve")
  p.areas:ClearAllPoints(); p.areas:SetPoint("TOPLEFT", 4, y)
  p.areas:SetText(L.HOL_P_AREAS:format(pvp and L.HOL_ON or L.HOL_OFF, pve and L.HOL_ON or L.HOL_OFF))
  local gm = API.IsGuildMaster()
  p.unlockPvp:SetShown(gm and true or false); p.unlockPve:SetShown(gm and true or false)
  if gm then
    setBtn(p.unlockPvp, pvp and L.HOL_LOCK_PVP or L.HOL_UNLOCK_PVP, p.unlockPvp.fn)
    setBtn(p.unlockPve, pve and L.HOL_LOCK_PVE or L.HOL_UNLOCK_PVE, p.unlockPve.fn)
    p.unlockPve:ClearAllPoints(); p.unlockPve:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y + 4)
    p.unlockPvp:ClearAllPoints(); p.unlockPvp:SetPoint("RIGHT", p.unlockPve, "LEFT", -6, 0)
  end
  y = y - 26

  -- new events: what I may create now
  local x, shown = 0, 0
  for _, b in ipairs(p.newBtns) do
    local ok = API.CanCreate(b.type)
    b:SetShown(ok and true or false)
    if ok then
      if x > 0 and x + b:GetWidth() > (p:GetWidth() or 600) then x = 0; y = y - 28 end
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, y)
      x = x + b:GetWidth() + 6; shown = shown + 1
    end
  end
  if shown > 0 then y = y - 30 end

  -- next events
  p.next:ClearAllPoints(); p.next:SetPoint("TOPLEFT", 0, y)
  y = y - 24
  local up = upcoming()
  for i, e in ipairs(up) do
    if i > 6 then break end
    local r = p.rows:Get(i)
    r.ev = e
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    r.icon:SetTexture(H.ICONS[e.type] or H.ICONS.hol_wv_gifts)
    r.when:SetText(API.FormatTime(e.start, "datetime"))
    local tn = L[H.TYPE[e.type].nameKey]
    local nm = e.name and e.name ~= "" and e.name or tn
    r.name:SetText(nm ~= tn and (nm .. "  |cff9a8f80" .. tn .. "|r") or nm)
    r.st:SetText(statusText(e))
    y = y - 32
  end
  p.rows:HideFrom(math.min(#up, 6) + 1)
  p.none:ClearAllPoints()
  if #up == 0 then p.none:SetPoint("TOPLEFT", 4, y - 2); p.none:SetText(L.HOL_P_NONE); p.none:Show(); y = y - 24 else p.none:Hide() end
  y = y - 8

  local ai = 0
  local function act(text, b1, f1, b2, f2)
    ai = ai + 1
    local r = p.acts:Get(ai)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    r.text:SetText(text)
    setBtn(r.b1, b1, f1); setBtn(r.b2, b2, f2)
    y = y - 26
  end

  -- Secret Santa: whom I give to, and "my gift has arrived"
  local santaShown = false
  for _, e in ipairs(API.GetEvents(function(e) return e.type == "hol_wv_santa" and e.status ~= "cancelled" and API.IsSigned(e) end)) do
    if (e.finish or 0) >= API.Now() then
      if not santaShown then p.santa:ClearAllPoints(); p.santa:SetPoint("TOPLEFT", 0, y); y = y - 24; santaShown = true end
      local pairs_ = H.SantaPairs(e)
      if not pairs_ then
        act(L.HOL_SANTA_WAIT:format(API.FormatTime(e.start, "datetime")))
      else
        local to = pairs_[H.Me()]
        local got = (e.scores and e.scores[H.Me()] and tonumber(e.scores[H.Me()].v) or 0) >= 1
        act(to and L.HOL_SANTA_YOU:format(API.DisplayName(to)) or L.HOL_SANTA_OUT,
          (not got and API.ContestRunning(e)) and L.HOL_SANTA_ARRIVED or nil, function() H.SantaReceived(e); API.Refresh() end)
        if got then act("|cff6fbf73" .. L.HOL_SANTA_THANKS .. "|r") end
      end
    end
  end
  p.santa:SetShown(santaShown)

  -- snowball duels: challenge, report, confirm
  local duelEv
  for _, e in ipairs(H.MyRunning("hol_wv_sduel")) do duelEv = e; break end
  local pend = H.PendingFor(nil)
  p.duelEv = duelEv
  local showRacer = duelEv ~= nil or #pend > 0
  p.duel:SetShown(showRacer)
  p.drop:SetShown(duelEv ~= nil); p.chal:SetShown(duelEv ~= nil); p.won:SetShown(duelEv ~= nil); p.lost:SetShown(duelEv ~= nil); p.duelHint:SetShown(duelEv ~= nil)
  if showRacer then
    p.duel:ClearAllPoints(); p.duel:SetPoint("TOPLEFT", 0, y); y = y - 26
    if duelEv then
      p.drop:ClearAllPoints(); p.drop:SetPoint("TOPLEFT", 4, y)
      p.chal:ClearAllPoints(); p.chal:SetPoint("LEFT", p.drop, "RIGHT", 8, 0); p.chal:SetWidth(130)
      p.won:ClearAllPoints(); p.won:SetPoint("LEFT", p.chal, "RIGHT", 16, 0); p.won:SetWidth(100)
      p.lost:ClearAllPoints(); p.lost:SetPoint("LEFT", p.won, "RIGHT", 6, 0); p.lost:SetWidth(100)
      if p.drop.Refresh then p.drop:Refresh() end
      y = y - 28
      local open = #H.MyOpenReports(duelEv)
      p.duelHint:ClearAllPoints(); p.duelHint:SetPoint("TOPLEFT", 4, y)
      local lid, lx = H.MyLive()
      local txt
      local left = lx and H.DuelLeft(lx)
      if lx and lx.state == "on" and left and left > lx.secs then txt = L.HOL_AUTO_SOON:format(API.DisplayName(lx.opp), left - lx.secs)
      elseif lx and lx.state == "on" then txt = "|cff6fbf73" .. L.HOL_AUTO_RUNNING:format(API.DisplayName(lx.opp), lx.hits, math.max(0, left or 0)) .. "|r"
      elseif lx then txt = L.HOL_AUTO_WAITING:format(API.DisplayName(lx.opp))
      elseif open > 0 then txt = L.HOL_DUEL_OPEN:format(open)
      else txt = L.HOL_DUEL_HINT end
      p.duelHint:SetText(L.HOL_SNOW_BAG:format(API.ItemCount(17202) or 0) .. "  ·  " .. txt)
      y = y - 20
    end
    for i, x in ipairs(pend) do
      if i > 5 then break end
      local d = x.d
      act(L.HOL_DUEL_PENDING:format(API.DisplayName(d.w), API.DisplayName(d.l), API.DisplayName(d.by)),
        L.HOL_DUEL_YES, function() H.AnswerDuel(x.id, true) end, L.HOL_DUEL_NO, function() H.AnswerDuel(x.id, false) end)
    end
  end
  p.acts:HideFrom(ai + 1)
end

API.AddModule(MOD, {
  label = function() return L.HOL_MOD end,
  icon = "Interface\\Icons\\INV_Holiday_Christmas_Present_01",
  category = "module",
  order = 13,
  badge = function()
    local n = #H.PendingFor(nil)
    for _, e in ipairs(upcoming()) do if not API.SignupStatus(e) and not API.ContestRunning(e) then n = n + 1 end end
    return n > 0 and tostring(n) or nil
  end,
  tabs = { { id = "holidays", label = function() return L.TAB_HOME end, build = build, refresh = refresh } },
})

API.AddHelp("holidays", function() return L.HOL_HELP_T, L.HOL_HELP_X end)
