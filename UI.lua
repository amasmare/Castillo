-- Castillo Guild Hall: the in-game window. Dark panels with gold accents, to
-- match the guild site. Built lazily the first time /castillo is typed.

local C = Castillo
local UI = {}
C.UI = UI

local COL = {
  bg = { 0.035, 0.04, 0.055, 0.97 }, side = { 0.05, 0.06, 0.085, 1 }, panel = { 0.07, 0.08, 0.115, 1 },
  panel2 = { 0.095, 0.11, 0.155, 1 }, dark = { 0.04, 0.045, 0.065, 1 }, line = { 0.15, 0.17, 0.23, 1 },
  line2 = { 0.2, 0.23, 0.3, 1 }, gold = { 0.89, 0.71, 0.35, 1 }, text = { 0.91, 0.92, 0.95, 1 },
  muted = { 0.54, 0.58, 0.66, 1 }, ink = { 0.11, 0.08, 0.01, 1 }, red = { 0.78, 0.22, 0.18, 1 },
  frame = { 0.5, 0.4, 0.2, 1 }, good = { 0.24, 0.81, 0.56, 1 }, warn = { 0.94, 0.64, 0.23, 1 },
}
local ROLE_COL = {
  T = { 0.42, 0.66, 1 }, H = { 0.37, 0.86, 0.62 }, M = { 1, 0.56, 0.42 }, R = { 0.78, 0.61, 1 },
  E = { 0.94, 0.64, 0.23 }, A = { 0.94, 0.36, 0.36 },
}
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local LOGO = "Fonts\\MORPHEUS.TTF"
local W, H, SIDE, PAD, HEADER = 900, 644, 170, 16, 64
local CW = W - SIDE - PAD * 2 -- content width

-- small builders ---------------------------------------------------------------
local function tex(parent, layer, c, a)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
  return t
end

local function fill(frame, c, layer)
  local t = tex(frame, layer, c)
  t:SetAllPoints()
  return t
end

local function border(frame, c)
  local e = {}
  for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = tex(frame, "BORDER", c)
    t:SetPoint(p[1])
    t:SetPoint(p[2])
    if i <= 2 then t:SetHeight(1) else t:SetWidth(1) end
    e[i] = t
  end
  frame.edges = e
end

local function setBorder(frame, c)
  for _, t in ipairs(frame.edges) do t:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
end

local function text(parent, size, c, head)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(head == "logo" and LOGO or FONT, size, "")
  if not fs:GetFont() then fs:SetFont(FONT, size, "") end
  c = c or COL.text
  fs:SetTextColor(c[1], c[2], c[3], 1)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function panel(parent, w, h)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h)
  fill(f, COL.panel)
  border(f, COL.line)
  return f
end

local function button(parent, label, w, h, onClick, gold)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.bg = fill(b, gold and COL.gold or COL.panel2)
  border(b, gold and COL.gold or COL.line2)
  local hl = tex(b, "HIGHLIGHT", { 1, 1, 1 }, 0.1)
  hl:SetAllPoints()
  b.label = text(b, 12, gold and COL.ink or COL.text)
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
  return b
end

local function editbox(parent, w, h, numeric, maxLetters)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, h)
  fill(e, COL.dark)
  border(e, COL.line2)
  e:SetFont(FONT, 12, "")
  e:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
  e:SetAutoFocus(false)
  e:SetTextInsets(6, 6, 0, 0)
  if numeric then e:SetNumeric(true) end
  if maxLetters then e:SetMaxLetters(maxLetters) end
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  return e
end

-- A scrolling list with a fixed pool of rows. make(row) builds a row once,
-- update(row, item) fills it.
local function list(parent, w, h, rowH, make, update)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h)
  f.rows, f.items, f.offset = {}, {}, 0
  local n = math.floor(h / rowH)
  for i = 1, n do
    local row = CreateFrame("Button", nil, f)
    row:SetSize(w, rowH)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
    make(row)
    f.rows[i] = row
  end
  function f:Render()
    local last = math.max(0, #self.items - n)
    if self.offset > last then self.offset = last end
    for i = 1, n do
      local item, row = self.items[i + self.offset], self.rows[i]
      if item then row.item = item; update(row, item); row:Show() else row:Hide() end
    end
  end
  function f:SetItems(items) self.items = items; self:Render() end
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(self, delta)
    self.offset = math.max(0, self.offset - delta * 3)
    self:Render()
  end)
  return f
end

local function classColor(name)
  local class = C.ClassOf(name)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c then return c.r, c.g, c.b end
  return 0.8, 0.82, 0.86
end

local function setClassIcon(t, name)
  local class = C.ClassOf(name)
  local co = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
  if co then
    t:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    t:SetTexCoord(co[1], co[2], co[3], co[4])
    t:Show()
  else t:Hide() end
end

local function fmtTime(t) return date("%a %d %b  %H:%M", t) end

local function relTime(t)
  local d = t - C.now()
  local a = math.abs(d)
  local s
  if a < 3600 then s = math.floor(a / 60 + 0.5) .. " min"
  elseif a < 172800 then s = math.floor(a / 3600 + 0.5) .. "h"
  else s = math.floor(a / 86400 + 0.5) .. " days" end
  return d > 0 and ("in " .. s) or (s .. " ago")
end

-- pages ----------------------------------------------------------------------
local pages, current, currentRaid = {}, "raids", nil
local frame, navButtons, meText = nil, {}, nil

local function show(name, raidId)
  current = name
  if raidId ~= nil then currentRaid = raidId end
  UI.Refresh()
end

-- raids list -----------------------------------------------------------------
local function buildRaids(p)
  p.title = text(p, 24, COL.gold, true)
  p.title:SetPoint("TOPLEFT", 0, 0)
  p.title:SetText("Raids")
  p.sub = text(p, 12, COL.muted)
  p.sub:SetPoint("TOPLEFT", 0, -30)
  p.new = button(p, "+ New raid", 110, 26, function() pages.edit.raidId = nil; pages.edit.loaded = false; show("edit") end, true)
  p.new:SetPoint("TOPRIGHT", 0, 0)
  p.import = button(p, "Import from site", 130, 26, function() pages.import.loaded = false; show("import") end)
  p.import:SetPoint("TOPRIGHT", -120, 0)
  p.emptyBox = panel(p, CW, 110)
  p.emptyBox:SetPoint("TOPLEFT", 0, -62)
  p.emptyTitle = text(p.emptyBox, 16, COL.gold)
  p.emptyTitle:SetPoint("TOP", 0, -30)
  p.emptyTitle:SetText("No raids planned")
  p.empty = text(p.emptyBox, 12, COL.muted)
  p.empty:SetPoint("TOP", 0, -58)
  p.list = list(p, CW, 468, 52, function(row)
    fill(row, COL.panel)
    border(row, COL.line)
    row:SetHeight(46)
    local hl = tex(row, "HIGHLIGHT", COL.gold, 0.07)
    hl:SetAllPoints()
    row.bar = tex(row, "ARTWORK", COL.red)
    row.bar:SetPoint("TOPLEFT")
    row.bar:SetPoint("BOTTOMLEFT")
    row.bar:SetWidth(3)
    row.name = text(row, 16, COL.text, true)
    row.name:SetPoint("TOPLEFT", 14, -7)
    row.name:SetWidth(380)
    row.when = text(row, 11, COL.muted)
    row.when:SetPoint("TOPLEFT", 14, -28)
    row.counts = text(row, 12, COL.text)
    row.counts:SetPoint("RIGHT", -150, 0)
    row.counts:SetJustifyH("RIGHT")
    row.mine = text(row, 12, COL.muted)
    row.mine:SetPoint("RIGHT", -14, 0)
    row.mine:SetJustifyH("RIGHT")
    row:SetScript("OnClick", function(self) show("raid", self.item.id) end)
  end, function(row, raid)
    local past = raid.time < C.now() - 6 * 3600
    row:SetAlpha(past and 0.55 or 1)
    row.name:SetText(raid.title)
    row.when:SetText(fmtTime(raid.time) .. "   |cffe3b558" .. relTime(raid.time) .. "|r")
    local c, n = { T = 0, H = 0, M = 0, R = 0 }, 0
    for _, s in pairs(raid.signups) do if c[s.c] then c[s.c] = c[s.c] + 1; n = n + 1 end end
    row.counts:SetText(string.format("%d signed   |cff6aa9ffT %d|r  |cff5fdc9fH %d|r  |cffff8f6bM %d|r  |cffc79bffR %d|r", n, c.T, c.H, c.M, c.R))
    local s = raid.signups[C.me]
    local code = s and C.ROLES[s.c] and s.c
    local col = code and ROLE_COL[code] or { 0.54, 0.58, 0.66 }
    row.mine:SetText(code and ("You: " .. C.ROLES[code]) or "Not signed")
    row.mine:SetTextColor(col[1], col[2], col[3])
  end)
  p.list:SetPoint("TOPLEFT", 0, -62)

  function p:Refresh()
    local items, t = {}, C.now()
    for _, raid in pairs(C.db.raids) do items[#items + 1] = raid end
    table.sort(items, function(a, b)
      local pa, pb = a.time < t - 6 * 3600, b.time < t - 6 * 3600
      if pa ~= pb then return pb end
      if pa then return a.time > b.time end
      return a.time < b.time
    end)
    self.list:SetItems(items)
    self.new:SetShown(C.CanEdit(C.me))
    self.import:SetShown(C.CanEdit(C.me))
    self.sub:SetText("Click a raid to sign up and see the teams.")
    self.emptyBox:SetShown(#items == 0)
    self.empty:SetText(C.CanEdit(C.me) and "No raids yet. Press + New raid to create the first one."
      or "No raids yet. They appear here as soon as a raid leader creates one.")
  end
end

-- one raid: sign-up and teams --------------------------------------------------
local function playerRow(row)
  local hl = tex(row, "HIGHLIGHT", { 1, 1, 1 }, 0.05)
  hl:SetAllPoints()
  row.tag = text(row, 11, COL.muted)
  row.tag:SetPoint("LEFT", 8, 0)
  row.att = tex(row, "ARTWORK", COL.good)
  row.att:SetPoint("TOPLEFT", 0, -2)
  row.att:SetPoint("BOTTOMLEFT", 0, 2)
  row.att:SetWidth(3)
  row.name = text(row, 12, COL.text)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(15, 15)
  row.icon:SetPoint("LEFT", 24, 0)
  row.name:SetPoint("LEFT", 44, 0)
  row.name:SetWidth(row:GetWidth() - 44 - 78)
  row.ilvl = text(row, 11, COL.muted)
  row.ilvl:SetPoint("RIGHT", -50, 0)
  row.ilvl:SetJustifyH("RIGHT")
  row.btn = {}
  for i = 1, 2 do
    local b = button(row, "+" .. (i == 1 and "X" or "Z"), 20, 16, function() C.Assign(C.db.raids[currentRaid], row.item.name, i) end)
    b:SetPoint("RIGHT", -4 - (2 - i) * 22, 0)
    b.label:SetFont(FONT, 10, "")
    row.btn[i] = b
  end
  row.remove = button(row, "x", 18, 16, function() C.Assign(C.db.raids[currentRaid], row.item.name, nil) end)
  row.remove:SetPoint("RIGHT", -4, 0)
end

local function fillPlayerRow(row, item)
  local raid = C.db.raids[currentRaid]
  if not raid then return end
  local code = item.code or "?"
  local col = ROLE_COL[code] or { 0.54, 0.58, 0.66 }
  row.tag:SetText(code == "E" and "?" or code)
  row.tag:SetTextColor(col[1], col[2], col[3])
  row.name:SetText(item.name)
  row.name:SetTextColor(classColor(item.name))
  setClassIcon(row.icon, item.name)
  -- once attendance is recorded: green bar = present, red bar = placed but not there
  local st = C.HasAttendance(raid) and C.AttStatus(raid, item.name)
  if st == "P" then row.att:SetColorTexture(COL.good[1], COL.good[2], COL.good[3], 1)
  elseif st == "N" then row.att:SetColorTexture(0.94, 0.36, 0.36, 1) end
  row.att:SetShown(st == "P" or st == "N")
  local il = C.Ilvl(item.name)
  row.ilvl:SetText(il and string.format("%.1f", il) or "")
  local edit = C.CanEdit(C.me)
  for i = 1, 2 do row.btn[i]:SetShown(edit and not item.team and code ~= "A" and raid.teams[i] ~= nil) end
  row.remove:SetShown(edit and item.team and true or false)
  row:SetAlpha(code == "A" and 0.5 or 1)
end

local function sortPlayers(items)
  table.sort(items, function(a, b)
    local ra, rb = C.ROLE_ORDER[a.code] or 9, C.ROLE_ORDER[b.code] or 9
    if ra ~= rb then return ra < rb end
    local ia, ib = C.Ilvl(a.name) or 0, C.Ilvl(b.name) or 0
    if ia ~= ib then return ia > ib end
    return a.name < b.name
  end)
end

local function buildRaid(p)
  p.back = button(p, "< Raids", 70, 22, function() show("raids") end)
  p.back:SetPoint("TOPLEFT", 0, 0)
  p.edit = button(p, "Edit raid", 80, 22, function() pages.edit.raidId = currentRaid; pages.edit.loaded = false; show("edit") end)
  p.edit:SetPoint("TOPRIGHT", 0, 0)
  p.record = button(p, "Record attendance", 140, 22, function()
    local raid = C.db.raids[currentRaid]
    if not raid then return end
    local added, total = C.RecordAttendance(raid)
    print("|cffe3b558Castillo:|r attendance recorded for " .. raid.title .. ": " .. total .. " in your group now, " .. added .. " new.")
    C.Refresh()
  end, true)
  p.record:SetPoint("TOPRIGHT", -88, 0)
  p.title = text(p, 22, COL.gold, true)
  p.title:SetPoint("TOPLEFT", 0, -30)
  p.sub = text(p, 12, COL.muted)
  p.sub:SetPoint("TOPLEFT", 0, -58)

  p.signLabel = text(p, 12, COL.muted)
  p.signLabel:SetPoint("TOPLEFT", 0, -90)
  p.signLabel:SetText("Your sign-up:")
  p.sign = {}
  for i, code in ipairs({ "T", "H", "M", "R", "E", "A" }) do
    local b = button(p, C.ROLES[code], 92, 24, function()
      local raid = C.db.raids[currentRaid]
      if raid then C.SignUp(raid, code) end
    end)
    b:SetPoint("TOPLEFT", 90 + (i - 1) * 100, -84)
    b.code = code
    p.sign[i] = b
  end

  local top, colH = -122, 426
  local widths = { 214, 230, 230 }
  local xs = { 0, 226, 468 }
  p.cols = {}
  for i = 1, 3 do
    local col = panel(p, widths[i], colH)
    col:SetPoint("TOPLEFT", xs[i], top)
    col.title = text(col, 14, i == 1 and COL.text or COL.gold, true)
    col.title:SetPoint("TOPLEFT", 10, -8)
    col.count = text(col, 12, COL.muted)
    col.count:SetPoint("TOPRIGHT", -10, -10)
    col.count:SetJustifyH("RIGHT")
    col.stats = text(col, 11, COL.muted)
    col.stats:SetPoint("TOPLEFT", 10, -30)
    local sep = tex(col, "ARTWORK", COL.line)
    sep:SetPoint("TOPLEFT", 0, -50)
    sep:SetPoint("TOPRIGHT", 0, -50)
    sep:SetHeight(1)
    col.list = list(col, widths[i] - 2, colH - 54, 22, playerRow, fillPlayerRow)
    col.list:SetPoint("TOPLEFT", 1, -52)
    p.cols[i] = col
  end
  p.cols[1].title:SetText("AVAILABLE")
  p.auto = button(p.cols[1], "Auto-balance", 92, 18, function()
    local raid = C.db.raids[currentRaid]
    if raid then C.AutoBalance(raid) end
  end, true)
  p.auto:SetPoint("TOPLEFT", 10, -28)
  p.auto.label:SetFont(FONT, 11, "")
  p.clear = button(p.cols[1], "Clear", 50, 18, function()
    local raid = C.db.raids[currentRaid]
    if raid then C.ClearTeams(raid) end
  end)
  p.clear:SetPoint("TOPLEFT", 108, -28)
  p.clear.label:SetFont(FONT, 11, "")
  for i = 2, 3 do
    local col = p.cols[i]
    col.invite = button(col, "Invite", 54, 18, function()
      local raid = C.db.raids[currentRaid]
      if raid then C.InviteTeam(raid, i - 1) end
    end)
    col.invite:SetPoint("TOPRIGHT", -8, -28)
    col.invite.label:SetFont(FONT, 11, "")
  end

  function p:Refresh()
    local raid = C.db.raids[currentRaid]
    if not raid then show("raids") return end
    local edit = C.CanEdit(C.me)
    self.edit:SetShown(edit)
    self.record:SetShown(edit)
    self.auto:SetShown(edit)
    self.clear:SetShown(edit)
    self.title:SetText(raid.title)
    local attText = ""
    if C.HasAttendance(raid) then
      local here, placed, extra = 0, 0, 0
      for _, team in ipairs(raid.teams) do
        for _, name in ipairs(team) do placed = placed + 1; if raid.att[name] then here = here + 1 end end
      end
      for name in pairs(raid.att) do if not C.TeamOf(raid, name) then extra = extra + 1 end end
      attText = "      |cff3ecf8eAttendance: " .. here .. " of " .. placed .. " placed players present|r" .. (extra > 0 and (", " .. extra .. " extra") or "")
    end
    self.sub:SetText(fmtTime(raid.time) .. "   |cffe3b558" .. relTime(raid.time) .. "|r   " .. #raid.teams .. " x " .. raid.size .. " players" .. attText)
    local mine = raid.signups[C.me]
    for _, b in ipairs(self.sign) do
      local on = mine and mine.c == b.code
      local c = ROLE_COL[b.code]
      setBorder(b, on and { c[1], c[2], c[3], 1 } or COL.line2)
      b.bg:SetColorTexture(on and c[1] * 0.25 or COL.panel2[1], on and c[2] * 0.25 or COL.panel2[2], on and c[3] * 0.25 or COL.panel2[3], 1)
      b.label:SetTextColor(on and c[1] or COL.text[1], on and c[2] or COL.text[2], on and c[3] or COL.text[3])
    end

    local avail, n = {}, 0
    for name, s in pairs(raid.signups) do
      if C.ROLES[s.c] and not C.TeamOf(raid, name) then
        avail[#avail + 1] = { name = name, code = s.c }
        if s.c ~= "A" and s.c ~= "E" then n = n + 1 end
      end
    end
    -- in the raid group but never signed up: list them so they can be placed
    if raid.att then
      for name in pairs(raid.att) do
        local s = raid.signups[name]
        if not (s and C.ROLES[s.c]) and not C.TeamOf(raid, name) then avail[#avail + 1] = { name = name } end
      end
    end
    sortPlayers(avail)
    self.cols[1].list:SetItems(avail)
    self.cols[1].count:SetText(n .. " unplaced")
    self.cols[1].stats:SetText(edit and "" or "Signed up, not in a team yet")

    for i = 2, 3 do
      local col, team = self.cols[i], raid.teams[i - 1]
      col:SetShown(team ~= nil)
      if team then
        local items, sum, cnt = {}, 0, 0
        for _, name in ipairs(team) do
          items[#items + 1] = { name = name, code = C.RoleOf(raid, name), team = i - 1 }
          local il = C.Ilvl(name)
          if il then sum = sum + il; cnt = cnt + 1 end
        end
        sortPlayers(items)
        col.list:SetItems(items)
        col.title:SetText(#raid.teams == 1 and "RAID" or C.TEAM_NAMES[i - 1])
        col.count:SetText((cnt > 0 and string.format("|cffe3b558iLvl %.1f|r    ", sum / cnt) or "") .. #team .. " / " .. raid.size)
        local c = C.Counts(raid, team)
        local tt, th = C.Target(raid, "T"), C.Target(raid, "H")
        col.stats:SetText(string.format("%sT %d/%d|r  %sH %d/%d|r  |cffff8f6bM %d|r  |cffc79bffR %d|r",
          c.T < tt and "|cfff0a23b" or "|cff6aa9ff", c.T, tt, c.H < th and "|cfff0a23b" or "|cff5fdc9f", c.H, th, c.M, c.R))
        col.invite:SetShown(edit)
      end
    end
  end
end

-- create / edit a raid ---------------------------------------------------------
local function buildEdit(p)
  p.title = text(p, 22, COL.gold, true)
  p.title:SetPoint("TOPLEFT", 0, 0)
  local function label(s, y)
    local l = text(p, 12, COL.muted)
    l:SetPoint("TOPLEFT", 0, y)
    l:SetText(s)
    return l
  end
  label("Raid name", -52)
  p.name = editbox(p, 320, 26, false, 40)
  p.name:SetPoint("TOPLEFT", 110, -46)
  label("Date (day / month)", -92)
  p.day = editbox(p, 44, 26, true, 2)
  p.day:SetPoint("TOPLEFT", 110, -86)
  p.month = editbox(p, 44, 26, true, 2)
  p.month:SetPoint("TOPLEFT", 162, -86)
  label("Time (hour : minute)", -132)
  p.hour = editbox(p, 44, 26, true, 2)
  p.hour:SetPoint("TOPLEFT", 110, -126)
  p.min = editbox(p, 44, 26, true, 2)
  p.min:SetPoint("TOPLEFT", 162, -126)
  p.tz = label("Use your own local time. Every member sees it converted to theirs.", -132)
  p.tz:ClearAllPoints()
  p.tz:SetPoint("TOPLEFT", 220, -132)
  label("Players per team", -172)
  p.sizes, p.size = { 5, 10, 20, 25, 40 }, 20
  p.sizeBtn = button(p, "20", 60, 26, function(self)
    local idx = 1
    for i, v in ipairs(p.sizes) do if v == p.size then idx = i end end
    p.size = p.sizes[idx % #p.sizes + 1]
    self.label:SetText(p.size)
  end)
  p.sizeBtn:SetPoint("TOPLEFT", 110, -166)
  label("Teams", -212)
  p.teams = 2
  p.teamsBtn = button(p, "2", 60, 26, function(self)
    p.teams = p.teams % 2 + 1
    self.label:SetText(p.teams)
  end)
  p.teamsBtn:SetPoint("TOPLEFT", 110, -206)
  p.hint = label("Click the buttons to change the number.", -212)
  p.hint:ClearAllPoints()
  p.hint:SetPoint("TOPLEFT", 180, -212)
  p.err = text(p, 12, COL.warn)
  p.err:SetPoint("TOPLEFT", 0, -250)

  p.save = button(p, "Save raid", 110, 28, function()
    local title = strtrim(p.name:GetText() or "")
    local d, m = tonumber(p.day:GetText()), tonumber(p.month:GetText())
    local hh, mm = tonumber(p.hour:GetText()), tonumber(p.min:GetText()) or 0
    if title == "" then p.err:SetText("Give the raid a name.") return end
    if not d or not m or not hh or d < 1 or d > 31 or m < 1 or m > 12 or hh > 23 or mm > 59 then
      p.err:SetText("Fill in a valid date and time.") return
    end
    local year = tonumber(date("%Y"))
    local when = time({ year = year, month = m, day = d, hour = hh, min = mm, sec = 0 })
    if when < time() - 86400 then when = time({ year = year + 1, month = m, day = d, hour = hh, min = mm, sec = 0 }) end
    -- store as server time so it compares with C.now()
    when = when + (C.now() - time())
    local raid = C.SaveRaid(p.raidId, title, when, p.size, p.teams)
    p.loaded = false
    show("raid", raid.id)
  end, true)
  p.save:SetPoint("TOPLEFT", 0, -280)
  p.cancel = button(p, "Cancel", 80, 28, function()
    p.loaded = false
    if p.raidId then show("raid", p.raidId) else show("raids") end
  end)
  p.cancel:SetPoint("TOPLEFT", 120, -280)
  p.del = button(p, "Delete raid", 110, 28, function(self)
    if not self.armed then
      self.armed = true
      self.label:SetText("Click again")
      return
    end
    self.armed = false
    local id = p.raidId
    p.loaded = false
    C.DeleteRaid(id)
    show("raids")
  end)
  p.del:SetPoint("TOPLEFT", CW - 110, -280)
  p.resetAtt = button(p, "Reset attendance", 130, 28, function()
    local raid = p.raidId and C.db.raids[p.raidId]
    if raid then C.ClearAttendance(raid); p.err:SetText("Attendance for this raid was reset.") end
  end)
  p.resetAtt:SetPoint("TOPLEFT", CW - 250, -280)

  function p:Refresh()
    if not C.CanEdit(C.me) then show("raids") return end
    if self.loaded then return end -- don't overwrite what the user is typing
    self.loaded = true
    local raid = self.raidId and C.db.raids[self.raidId]
    self.title:SetText(raid and "Edit raid" or "New raid")
    local t = raid and (raid.time - (C.now() - time())) or (time() + 86400)
    self.name:SetText(raid and raid.title or "")
    self.day:SetText(tonumber(date("%d", t)))
    self.month:SetText(tonumber(date("%m", t)))
    self.hour:SetText(raid and tonumber(date("%H", t)) or 20)
    self.min:SetText(raid and date("%M", t) or "00")
    self.size = raid and raid.size or 20
    self.teams = raid and math.min(#raid.teams, 2) or 2
    self.sizeBtn.label:SetText(self.size)
    self.teamsBtn.label:SetText(self.teams)
    self.err:SetText("")
    self.del.armed = false
    self.del.label:SetText("Delete raid")
    self.del:SetShown(raid ~= nil)
    self.resetAtt:SetShown(raid ~= nil and C.HasAttendance(raid))
  end
end

-- import teams from the guild site ---------------------------------------------
local function buildImport(p)
  p.title = text(p, 22, COL.gold, true)
  p.title:SetPoint("TOPLEFT", 0, 0)
  p.title:SetText("Import from site")
  p.sub = text(p, 12, COL.muted)
  p.sub:SetPoint("TOPLEFT", 0, -30)
  p.sub:SetWidth(CW)
  p.sub:SetWordWrap(true)
  p.sub:SetText("On the guild site open the raid and press Copy for addon. Click the box below, press Ctrl+V, then Import. The raid, its teams and everyone's role are sent to all guild members who have the addon.")
  local box = panel(p, CW, 180)
  box:SetPoint("TOPLEFT", 0, -76)
  p.code = CreateFrame("EditBox", nil, box)
  p.code:SetMultiLine(true)
  p.code:SetMaxLetters(0)
  p.code:SetAutoFocus(false)
  p.code:SetFont(FONT, 11, "")
  p.code:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
  p.code:SetPoint("TOPLEFT", 10, -10)
  p.code:SetWidth(CW - 20)
  p.code:SetHeight(160)
  p.code:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() p.code:SetFocus() end)
  box:SetClipsChildren(true)
  p.go = button(p, "Import", 110, 28, function()
    local raid, msg = C.ImportCode(p.code:GetText())
    p.result:SetText(msg or "")
    p.result:SetTextColor(raid and COL.good[1] or COL.warn[1], raid and COL.good[2] or COL.warn[2], raid and COL.good[3] or COL.warn[3])
    if raid then
      p.code:SetText("")
      p.code:ClearFocus()
      p.last = raid.id
      p.open:Show()
    end
  end, true)
  p.go:SetPoint("TOPLEFT", 0, -268)
  p.cancel = button(p, "Back", 80, 28, function() show("raids") end)
  p.cancel:SetPoint("TOPLEFT", 120, -268)
  p.open = button(p, "Open the raid", 120, 28, function() if p.last then show("raid", p.last) end end)
  p.open:SetPoint("TOPLEFT", 210, -268)
  p.site = button(p, "Import raids sent by the site", 250, 28, function()
    local n, msg = C.ImportSiteData(true)
    p.result:SetText(msg or "")
    local ok = n and n > 0
    p.result:SetTextColor(ok and COL.good[1] or COL.warn[1], ok and COL.good[2] or COL.warn[2], ok and COL.good[3] or COL.warn[3])
  end, true)
  p.site:SetPoint("TOPLEFT", CW - 250, -268)
  p.result = text(p, 12, COL.good)
  p.result:SetPoint("TOPLEFT", 0, -310)
  p.result:SetWidth(CW)
  p.result:SetWordWrap(true)

  function p:Refresh()
    if not C.CanEdit(C.me) then show("raids") return end
    if self.loaded then return end
    self.loaded = true
    self.code:SetText("")
    self.result:SetText("")
    self.open:Hide()
    self.site.label:SetText("Import raids sent by the site (" .. C.SiteRaidCount() .. ")")
  end
end

-- roster -----------------------------------------------------------------------
local function buildRoster(p)
  p.title = text(p, 24, COL.gold, true)
  p.title:SetPoint("TOPLEFT", 0, 0)
  p.title:SetText("Roster")
  p.sub = text(p, 12, COL.muted)
  p.sub:SetPoint("TOPLEFT", 0, -30)
  local head = panel(p, CW, 26)
  head:SetPoint("TOPLEFT", 0, -58)
  local function h(s, x, right)
    local l = text(head, 11, COL.muted)
    if right then l:SetPoint("RIGHT", x, 0); l:SetJustifyH("RIGHT") else l:SetPoint("LEFT", x, 0) end
    l:SetText(s)
  end
  h("CHARACTER", 52)
  h("LEVEL", 330)
  h("ITEM LEVEL", 430)
  h("LAST REPORT", -14, true)
  p.list = list(p, CW, 448, 28, function(row)
    local hl = tex(row, "HIGHLIGHT", { 1, 1, 1 }, 0.05)
    hl:SetAllPoints()
    local line = tex(row, "ARTWORK", COL.line, 0.6)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    row.dot = tex(row, "ARTWORK", COL.good)
    row.dot:SetSize(8, 8)
    row.dot:SetPoint("LEFT", 10, 0)
    row.name = text(row, 13, COL.text)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 26, 0)
    row.name:SetPoint("LEFT", 52, 0)
    row.name:SetWidth(270)
    row.level = text(row, 12, COL.muted)
    row.level:SetPoint("LEFT", 330, 0)
    row.ilvl = text(row, 13, COL.gold)
    row.ilvl:SetPoint("LEFT", 430, 0)
    row.seen = text(row, 12, COL.muted)
    row.seen:SetPoint("RIGHT", -14, 0)
    row.seen:SetJustifyH("RIGHT")
  end, function(row, item)
    local m = C.roster[item.name]
    row.name:SetText(item.name .. (C.CanEdit(item.name) and "  |cffe3b558(leader)|r" or ""))
    row.name:SetTextColor(classColor(item.name))
    setClassIcon(row.icon, item.name)
    row.level:SetText(m and m.level or "")
    row.ilvl:SetText(string.format("%.1f", item.i / 10))
    row.seen:SetText(date("%d %b", item.t))
    local on = m and m.online
    row.dot:SetColorTexture(on and COL.good[1] or 0.3, on and COL.good[2] or 0.32, on and COL.good[3] or 0.38, 1)
  end)
  p.list:SetPoint("TOPLEFT", 0, -86)

  function p:Refresh()
    local items = {}
    for name, g in pairs(C.db.gear) do
      if C.roster[name] or not C.rosterLoaded then items[#items + 1] = { name = name, i = g.i, t = g.t } end
    end
    table.sort(items, function(a, b) if a.i ~= b.i then return a.i > b.i end return a.name < b.name end)
    self.list:SetItems(items)
    self.sub:SetText(#items .. " members use the addon   |   " .. C.rosterOnline .. " of " .. C.rosterCount .. " guild members online")
  end
end

-- attendance ---------------------------------------------------------------------
local ATT_COLS = 6
local ATT_COL = { P = COL.good, N = { 0.94, 0.36, 0.36, 1 }, A = { 0.45, 0.48, 0.55, 1 } }

local function buildAttendance(p)
  p.title = text(p, 24, COL.gold, true)
  p.title:SetPoint("TOPLEFT", 0, 0)
  p.title:SetText("Attendance")
  p.sub = text(p, 12, COL.muted)
  p.sub:SetPoint("TOPLEFT", 0, -30)
  p.sub:SetWidth(CW)
  p.sub:SetWordWrap(true)
  local head = panel(p, CW, 34)
  head:SetPoint("TOPLEFT", 0, -70)
  local hl = text(head, 11, COL.muted)
  hl:SetPoint("LEFT", 52, 0)
  hl:SetText("PLAYER")
  local hr = text(head, 11, COL.muted)
  hr:SetPoint("RIGHT", -14, 0)
  hr:SetJustifyH("RIGHT")
  hr:SetText("RATE")
  p.heads = {}
  for i = 1, ATT_COLS do
    local h = text(head, 10, COL.muted)
    h:SetPoint("CENTER", head, "LEFT", 290 + (i - 1) * 58, 0)
    h:SetJustifyH("CENTER")
    h:SetWordWrap(true)
    h:SetWidth(56)
    p.heads[i] = h
  end
  p.list = list(p, CW, 416, 26, function(row)
    local hlt = tex(row, "HIGHLIGHT", { 1, 1, 1 }, 0.05)
    hlt:SetAllPoints()
    local line = tex(row, "ARTWORK", COL.line, 0.6)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 26, 0)
    row.name = text(row, 13, COL.text)
    row.name:SetPoint("LEFT", 52, 0)
    row.name:SetWidth(200)
    row.marks = {}
    for i = 1, ATT_COLS do
      local m = row:CreateTexture(nil, "ARTWORK")
      m:SetSize(12, 12)
      m:SetPoint("CENTER", row, "LEFT", 290 + (i - 1) * 58, 0)
      row.marks[i] = m
    end
    row.rate = text(row, 13, COL.text)
    row.rate:SetPoint("RIGHT", -14, 0)
    row.rate:SetJustifyH("RIGHT")
  end, function(row, item)
    row.name:SetText(item.name)
    row.name:SetTextColor(classColor(item.name))
    setClassIcon(row.icon, item.name)
    for i = 1, ATT_COLS do
      local c = ATT_COL[item.marks[i] or ""]
      if c then row.marks[i]:SetColorTexture(c[1], c[2], c[3], 1) else row.marks[i]:SetColorTexture(1, 1, 1, 0.06) end
      row.marks[i]:SetShown(item.cols >= i)
    end
    local c = item.rate >= 0.8 and COL.good or item.rate >= 0.5 and COL.warn or ATT_COL.N
    row.rate:SetText(string.format("%d%%   |cff8a93a8%d / %d|r", math.floor(item.rate * 100 + 0.5), item.present, item.counted))
    row.rate:SetTextColor(c[1], c[2], c[3])
  end)
  p.list:SetPoint("TOPLEFT", 0, -106)

  function p:Refresh()
    local raids = {}
    for _, raid in pairs(C.db.raids) do
      if C.HasAttendance(raid) then raids[#raids + 1] = raid end
    end
    table.sort(raids, function(a, b) return a.time < b.time end)
    local shown = {}
    for i = math.max(1, #raids - ATT_COLS + 1), #raids do shown[#shown + 1] = raids[i] end
    for i = 1, ATT_COLS do
      local raid = shown[i]
      self.heads[i]:SetText(raid and (date("%d %b", raid.time) .. "\n" .. string.sub(raid.title, 1, 9)) or "")
    end
    local people = {}
    for _, raid in ipairs(raids) do
      local seen = {}
      for name in pairs(raid.att) do seen[name] = true end
      for _, team in ipairs(raid.teams) do for _, name in ipairs(team) do seen[name] = true end end
      for name in pairs(seen) do
        local it = people[name]
        if not it then it = { name = name, present = 0, counted = 0, marks = {}, cols = #shown }; people[name] = it end
        it.counted = it.counted + 1
        if raid.att[name] then it.present = it.present + 1 end
      end
    end
    local items = {}
    for name, it in pairs(people) do
      for i, raid in ipairs(shown) do it.marks[i] = C.AttStatus(raid, name) end
      it.rate = it.counted > 0 and it.present / it.counted or 0
      items[#items + 1] = it
    end
    table.sort(items, function(a, b)
      if a.rate ~= b.rate then return a.rate > b.rate end
      if a.counted ~= b.counted then return a.counted > b.counted end
      return a.name < b.name
    end)
    self.list:SetItems(items)
    if #raids == 0 then
      self.sub:SetText("No attendance recorded yet. During a raid, a leader in the group records it automatically, or presses Record attendance on the raid page.")
    else
      self.sub:SetText("Who really showed up, from " .. #raids .. " raid(s).  |cff3ecf8eGreen|r = present   |cffef5b5bRed|r = placed in a team but not there   |cff8a93a8Grey|r = signed absent.  Rate = raids attended out of raids they were expected at.")
    end
  end
end

-- leaders ------------------------------------------------------------------------
local function buildLeaders(p)
  p.title = text(p, 24, COL.gold, true)
  p.title:SetPoint("TOPLEFT", 0, 0)
  p.title:SetText("Raid leaders")
  p.sub = text(p, 12, COL.muted)
  p.sub:SetPoint("TOPLEFT", 0, -30)
  p.sub:SetWidth(CW)
  p.sub:SetWordWrap(true)
  p.rankText = text(p, 13, COL.text)
  p.rankText:SetPoint("TOPLEFT", 0, -76)
  p.less = button(p, "-", 24, 22, function() C.SetOfficerRank(math.max(0, C.db.officerRank - 1)) end)
  p.less:SetPoint("TOPLEFT", 420, -72)
  p.more = button(p, "+", 24, 22, function() C.SetOfficerRank(math.min(8, C.db.officerRank + 1)) end)
  p.more:SetPoint("TOPLEFT", 448, -72)
  p.addLabel = text(p, 12, COL.muted)
  p.addLabel:SetPoint("TOPLEFT", 0, -116)
  p.addLabel:SetText("Add a leader (full name)")
  p.add = editbox(p, 240, 26, false, 40)
  p.add:SetPoint("TOPLEFT", 150, -110)
  p.err = text(p, 12, COL.warn)
  p.err:SetPoint("TOPLEFT", 480, -116)
  p.addBtn = button(p, "Add", 70, 26, function()
    local want = string.lower(strtrim(p.add:GetText() or ""))
    if want == "" then return end
    for name in pairs(C.roster) do
      if string.lower(name) == want then
        C.SetLeader(name, true)
        p.add:SetText("")
        p.err:SetText("")
        return
      end
    end
    p.err:SetText("No guild member with that name.")
  end, true)
  p.addBtn:SetPoint("TOPLEFT", 398, -110)
  p.list = list(p, CW, 384, 28, function(row)
    fill(row, COL.panel)
    local line = tex(row, "ARTWORK", COL.line)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    row.name = text(row, 13, COL.text)
    row.name:SetPoint("LEFT", 12, 0)
    row.role = text(row, 12, COL.muted)
    row.role:SetPoint("LEFT", 300, 0)
    row.remove = button(row, "Remove", 70, 20, function() C.SetLeader(row.item.name, false) end)
    row.remove:SetPoint("RIGHT", -8, 0)
  end, function(row, item)
    row.name:SetText(item.name)
    row.name:SetTextColor(classColor(item.name))
    row.role:SetText(item.role)
    row.remove:SetShown((item.named and C.IsOfficer(C.me)) and true or false)
  end)
  p.list:SetPoint("TOPLEFT", 0, -150)

  function p:Refresh()
    local officer, gm = C.IsOfficer(C.me), C.IsGM(C.me)
    self.sub:SetText("Leaders can create raids and build teams. The guild master and officer ranks always can; officers can also name other members as raid leaders here.")
    local rankName
    if GuildControlGetRankName then
      local ok, n = pcall(GuildControlGetRankName, C.db.officerRank + 1)
      if ok then rankName = n end
    end
    self.rankText:SetText("Officer ranks: guild master down to rank " .. (C.db.officerRank + 1) .. (rankName and rankName ~= "" and (" (" .. rankName .. ")") or ""))
    self.less:SetShown(gm)
    self.more:SetShown(gm)
    self.add:SetShown(officer)
    self.addBtn:SetShown(officer)
    self.addLabel:SetShown(officer)
    local items = {}
    for name, m in pairs(C.roster) do
      if m.rank <= C.db.officerRank then
        items[#items + 1] = { name = name, role = m.rank == 0 and "Guild master" or "Officer", order = m.rank }
      elseif C.IsLeader(name) then
        items[#items + 1] = { name = name, role = "Raid leader", order = 50, named = true }
      end
    end
    table.sort(items, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.name < b.name end)
    self.list:SetItems(items)
  end
end

-- window -------------------------------------------------------------------------
local headNext, headNextSub

local function icon(parent, path, size)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetSize(size, size)
  t:SetTexture(path)
  t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  return t
end

-- Size and position are remembered. Positions are kept in screen units so they
-- survive a change of size.
local function savePlace()
  local ui, s = UIParent:GetEffectiveScale(), frame:GetEffectiveScale()
  C.db.ui = C.db.ui or {}
  C.db.ui.scale = frame:GetScale()
  C.db.ui.x = frame:GetLeft() * s / ui
  C.db.ui.y = frame:GetTop() * s / ui
end

local function place(scale, x, y)
  frame:SetScale(scale)
  frame:ClearAllPoints()
  if x and y then frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
  else frame:SetPoint("CENTER") end
end

local function build()
  frame = CreateFrame("Frame", "CastilloFrame", UIParent)
  frame:SetSize(W, H)
  frame:SetFrameStrata("HIGH")
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePlace() end)
  fill(frame, COL.bg)
  border(frame, COL.frame)
  if UISpecialFrames then table.insert(UISpecialFrames, "CastilloFrame") end
  local saved = C.db.ui or {}
  place(math.max(0.6, math.min(1.6, saved.scale or 1)), saved.x, saved.y)

  -- header banner
  local head = CreateFrame("Frame", nil, frame)
  head:SetPoint("TOPLEFT", 1, -1)
  head:SetPoint("TOPRIGHT", -1, -1)
  head:SetHeight(HEADER)
  local hb = head:CreateTexture(nil, "BACKGROUND")
  hb:SetAllPoints()
  hb:SetColorTexture(1, 1, 1, 1)
  local okGrad = hb.SetGradient and CreateColor
    and pcall(hb.SetGradient, hb, "HORIZONTAL", CreateColor(0.2, 0.12, 0.05, 1), CreateColor(0.05, 0.055, 0.085, 1))
  if not okGrad then hb:SetColorTexture(0.1, 0.075, 0.05, 1) end
  local hline = tex(head, "ARTWORK", COL.gold, 0.55)
  hline:SetPoint("BOTTOMLEFT")
  hline:SetPoint("BOTTOMRIGHT")
  hline:SetHeight(1)

  local crest = CreateFrame("Frame", nil, head)
  crest:SetSize(42, 42)
  crest:SetPoint("LEFT", 14, 0)
  fill(crest, COL.dark)
  border(crest, COL.gold)
  local ci = icon(crest, "Interface\\Icons\\INV_Banner_03", 38)
  ci:SetPoint("CENTER")
  local name = text(head, 24, COL.gold, "logo")
  name:SetPoint("TOPLEFT", 68, -12)
  -- shows the player's own guild, so the addon also suits other guilds
  name:SetText(string.upper((GetGuildInfo and GetGuildInfo("player")) or "Guild Hall"))
  local sub = text(head, 11, COL.muted)
  sub:SetPoint("TOPLEFT", 69, -40)
  sub:SetText("GUILD HALL   |   WORLD OF WARCRAFT: FOREVER")

  local close = button(head, "x", 24, 24, function() frame:Hide() end)
  close:SetPoint("RIGHT", -14, 0)
  local nl = text(head, 10, COL.muted)
  nl:SetPoint("TOPRIGHT", -56, -12)
  nl:SetJustifyH("RIGHT")
  nl:SetText("NEXT RAID")
  headNext = text(head, 15, COL.gold)
  headNext:SetPoint("TOPRIGHT", -56, -25)
  headNext:SetJustifyH("RIGHT")
  headNextSub = text(head, 11, COL.muted)
  headNextSub:SetPoint("TOPRIGHT", -56, -44)
  headNextSub:SetJustifyH("RIGHT")

  -- sidebar
  local side = CreateFrame("Frame", nil, frame)
  side:SetPoint("TOPLEFT", 1, -(HEADER + 1))
  side:SetPoint("BOTTOMLEFT", 1, 1)
  side:SetWidth(SIDE)
  fill(side, COL.side)
  local sline = tex(side, "ARTWORK", COL.line)
  sline:SetPoint("TOPRIGHT")
  sline:SetPoint("BOTTOMRIGHT")
  sline:SetWidth(1)
  local section = text(side, 10, COL.muted)
  section:SetPoint("TOPLEFT", 16, -16)
  section:SetText("GUILD")

  local nav = {
    { "raids", "Raids", "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
    { "roster", "Roster", "Interface\\Icons\\INV_Misc_GroupNeedMore" },
    { "attendance", "Attendance", "Interface\\Icons\\INV_Misc_Note_01" },
    { "leaders", "Raid leaders", "Interface\\Icons\\INV_Crown_01" },
  }
  for i, def in ipairs(nav) do
    local b = CreateFrame("Button", nil, side)
    b:SetSize(SIDE - 16, 32)
    b:SetPoint("TOPLEFT", 8, -36 - (i - 1) * 36)
    b.bg = fill(b, COL.gold)
    b.bg:SetAlpha(0)
    b.bar = tex(b, "ARTWORK", COL.gold)
    b.bar:SetPoint("TOPLEFT")
    b.bar:SetPoint("BOTTOMLEFT")
    b.bar:SetWidth(3)
    local hl = tex(b, "HIGHLIGHT", { 1, 1, 1 }, 0.05)
    hl:SetAllPoints()
    b.icon = icon(b, def[3], 20)
    b.icon:SetPoint("LEFT", 12, 0)
    b.label = text(b, 13, COL.muted)
    b.label:SetPoint("LEFT", 40, 0)
    b.label:SetText(def[2])
    b.page = def[1]
    b:SetScript("OnClick", function() show(def[1]) end)
    navButtons[i] = b
  end

  local foot = tex(side, "ARTWORK", COL.line)
  foot:SetPoint("BOTTOMLEFT", 10, 54)
  foot:SetPoint("BOTTOMRIGHT", -10, 54)
  foot:SetHeight(1)
  meText = text(side, 12, COL.text)
  meText:SetPoint("BOTTOMLEFT", 14, 30)
  meText:SetWidth(SIDE - 24)
  UI.meRole = text(side, 11, COL.muted)
  UI.meRole:SetPoint("BOTTOMLEFT", 14, 13)

  -- pages
  local builders = { raids = buildRaids, raid = buildRaid, edit = buildEdit, import = buildImport, roster = buildRoster, attendance = buildAttendance, leaders = buildLeaders }
  for key, fn in pairs(builders) do
    local p = CreateFrame("Frame", nil, frame)
    p:SetPoint("TOPLEFT", SIDE + PAD, -(HEADER + PAD))
    p:SetSize(CW, H - HEADER - PAD * 2)
    p:Hide()
    fn(p)
    pages[key] = p
  end

  -- resize grip: drag the bottom-right corner to make the window bigger or smaller
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(18, 18)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel(frame:GetFrameLevel() + 20)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function(self)
    local ui, s = UIParent:GetEffectiveScale(), frame:GetEffectiveScale()
    local left, top = frame:GetLeft() * s / ui, frame:GetTop() * s / ui
    self:SetScript("OnUpdate", function()
      local cx = GetCursorPosition() / ui
      place(math.max(0.6, math.min(1.6, (cx - left) / W)), left, top)
    end)
  end)
  grip:SetScript("OnMouseUp", function(self)
    self:SetScript("OnUpdate", nil)
    savePlace()
  end)
  grip:SetScript("OnEnter", function(self)
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
      GameTooltip:SetText("Drag to resize")
      GameTooltip:Show()
    end
  end)
  grip:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

  frame:Hide()
end

function UI.Refresh()
  if not frame or not frame:IsShown() then return end
  for key, p in pairs(pages) do p:SetShown(key == current) end
  for _, b in ipairs(navButtons) do
    local on = b.page == current or (b.page == "raids" and (current == "raid" or current == "edit" or current == "import"))
    b.bg:SetAlpha(on and 0.12 or 0)
    b.bar:SetShown(on)
    b.icon:SetDesaturated(not on)
    b.icon:SetAlpha(on and 1 or 0.7)
    local c = on and COL.gold or COL.muted
    b.label:SetTextColor(c[1], c[2], c[3])
  end
  local role = C.db.testLeader and "Leader (test mode)" or C.IsGM(C.me) and "Guild master" or C.IsOfficer(C.me) and "Officer" or C.IsLeader(C.me) and "Raid leader" or "Member"
  meText:SetText(C.me or "")
  meText:SetTextColor(classColor(C.me))
  UI.meRole:SetText(role .. "   v" .. C.VERSION)

  local nextRaid
  for _, raid in pairs(C.db.raids) do
    if raid.time > C.now() - 3 * 3600 and (not nextRaid or raid.time < nextRaid.time) then nextRaid = raid end
  end
  headNext:SetText(nextRaid and nextRaid.title or "Nothing planned")
  headNextSub:SetText(nextRaid and (fmtTime(nextRaid.time) .. "   " .. relTime(nextRaid.time)) or "")

  local p = pages[current]
  if p and p.Refresh then p:Refresh() end
end

function UI.Toggle()
  if not C.db or not C.me then return end
  if not frame then build() end
  if frame:IsShown() then frame:Hide() else frame:Show(); UI.Refresh() end
end
