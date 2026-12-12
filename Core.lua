-- Castillo Guild Hall: data, permissions and guild sync.
-- There is no server. Every member's addon keeps a copy of the data and they
-- exchange changes over the hidden guild addon channel.
--
-- Who may change raids and teams: the guild master, officer ranks, and the
-- named raid leaders the officers publish. Every raid/team/leader message is
-- checked against the sender's guild rank, which the game server stamps and an
-- addon cannot fake. Sign-ups and gear are accepted from anyone in the guild.

Castillo = Castillo or {}
local C = Castillo
C.VERSION = "0.6.0"

local PREFIX = "CASTILLO1"
local DB

C.ROLES = { T = "Tank", H = "Healer", M = "Melee", R = "Ranged", E = "Tentative", A = "Absent" }
C.ROLE_ORDER = { T = 1, H = 2, M = 3, R = 4, E = 5, A = 6 }
C.TEAM_NAMES = { "TEAM X", "TEAM Z" }

local function now() return (GetServerTime and GetServerTime()) or time() end
C.now = now

-- names ----------------------------------------------------------------------
local realm
local function norm(name)
  if not name or name == "" then return nil end
  if realm == nil then
    realm = (GetRealmName and GetRealmName()) or ""
    realm = string.gsub(realm, "%s", "")
  end
  if realm ~= "" then
    local suffix = "-" .. realm
    if string.sub(name, -string.len(suffix)) == suffix then
      name = string.sub(name, 1, -string.len(suffix) - 1)
    end
  end
  return name
end
C.Norm = norm

local function unitFullName(unit)
  local ok, n = pcall(GetUnitName, unit, true)
  if ok and n and n ~= "" then return norm(n) end
  local a = UnitName(unit)
  return norm(a)
end
C.UnitFullName = unitFullName

-- guild roster ---------------------------------------------------------------
C.roster = {}
C.rosterCount, C.rosterOnline = 0, 0

local function scanRoster()
  local n = (GetNumGuildMembers and GetNumGuildMembers()) or 0
  if not n or n == 0 then return end
  local r, online = {}, 0
  for i = 1, n do
    local name, _, rankIndex, level, _, _, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
    name = norm(name)
    if name then
      r[name] = { rank = rankIndex, class = classFile, online = isOnline and true or false, level = level }
      if isOnline then online = online + 1 end
    end
  end
  C.roster, C.rosterCount, C.rosterOnline, C.rosterLoaded = r, n, online, true
end

local function requestRoster()
  if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
  elseif GuildRoster then pcall(GuildRoster) end
end

function C.RankOf(name) local m = C.roster[name]; return m and m.rank end
function C.IsGM(name) return C.RankOf(name) == 0 end
function C.IsOfficer(name) local r = C.RankOf(name); return r ~= nil and r <= DB.officerRank end
function C.IsLeader(name) return DB.leaders.names[name] and true or false end
function C.CanEdit(name)
  -- Test mode (/cas leader): this player sees the leader tools on their own
  -- screen. Other members' addons still check the real guild rank and leader
  -- list, so nothing a test leader does is accepted by anyone else.
  if name == C.me and DB.testLeader then return true end
  return C.IsOfficer(name) or (C.RankOf(name) ~= nil and C.IsLeader(name)) end
function C.ClassOf(name) local m = C.roster[name]; return m and m.class end

-- sending (throttled: the game allows a short burst, then about one a second)
local queue, tokens = {}, 8

local function send(msg)
  if string.len(msg) > 255 then return end
  if #queue > 400 then return end
  queue[#queue + 1] = msg
end

local function pump()
  tokens = math.min(8, tokens + 0.25)
  while #queue > 0 and tokens >= 1 do
    if not IsInGuild() then wipe(queue) return end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, queue[1], "GUILD")
    if ok and (res == nil or res == true or res == 0) then
      table.remove(queue, 1)
      tokens = tokens - 1
    else
      tokens = 0 -- throttled or locked down (boss fight): try again in a second
      break
    end
  end
end

-- "head" .. "item,item,..." split over as many messages as needed.
-- headFn(part) builds the head for that part number.
local function sendPacked(headFn, items)
  local part, buf = 1, ""
  if #items == 0 then send(headFn(1)) return end
  for _, item in ipairs(items) do
    local head = headFn(part)
    if buf ~= "" and string.len(head) + string.len(buf) + 1 + string.len(item) > 240 then
      send(head .. buf)
      part, buf = part + 1, ""
    end
    buf = (buf == "" and item) or (buf .. "," .. item)
  end
  if buf ~= "" then send(headFn(part) .. buf) end
end

local function clean(s) return (string.gsub(tostring(s or ""), "[%^,:]", " ")) end

-- raids ----------------------------------------------------------------------
function C.NewId() return string.format("%x%04x", now(), math.random(0, 65535)) end

function C.RoleOf(raid, name)
  local s = raid.signups[name]
  if s and C.ROLES[s.c] then return s.c end
  return nil
end

function C.Counts(raid, names)
  local c = { T = 0, H = 0, M = 0, R = 0 }
  for _, name in ipairs(names) do
    local r = C.RoleOf(raid, name)
    if r and c[r] then c[r] = c[r] + 1 end
  end
  return c
end

function C.Target(raid, role)
  if role == "T" then return raid.size >= 40 and 4 or 2 end
  if role == "H" then return math.floor(raid.size * 0.25 + 0.5) end
  return nil
end

function C.TeamOf(raid, name)
  for ti, team in ipairs(raid.teams) do
    for i, n in ipairs(team) do if n == name then return ti, i end end
  end
  return nil
end

function C.Ilvl(name) local g = DB.gear[name]; return g and g.i / 10 or nil end

function C.SendRaid(raid)
  send(table.concat({ "R", raid.id, raid.rev, raid.time, raid.size, #raid.teams, clean(raid.title) }, "^"))
  for ti, team in ipairs(raid.teams) do
    sendPacked(function(part) return "T^" .. raid.id .. "^" .. raid.rev .. "^" .. ti .. "^" .. part .. "^" end, team)
  end
end

function C.SendSignups(raid)
  local items = {}
  for name, s in pairs(raid.signups) do
    items[#items + 1] = name .. ":" .. s.c .. ":" .. string.format("%x", s.t)
  end
  if #items > 0 then sendPacked(function() return "U^" .. raid.id .. "^" end, items) end
end

local dirty, dirtyTimer = {}, false
local function flushDirty()
  dirtyTimer = false
  for id in pairs(dirty) do
    local raid = DB.raids[id]
    if raid then C.SendRaid(raid) end
  end
  wipe(dirty)
end

-- Call after any change to a raid's details or teams (editors only).
function C.TouchRaid(raid)
  raid.rev = math.max(now(), (raid.rev or 0) + 1)
  dirty[raid.id] = true
  if not dirtyTimer then dirtyTimer = true; C_Timer.After(1.5, flushDirty) end
  C.Refresh()
end

function C.SaveRaid(id, title, when, size, nteams)
  local raid = id and DB.raids[id]
  if not raid then
    raid = { id = C.NewId(), teams = {}, signups = {}, rev = 0 }
    DB.raids[raid.id] = raid
  end
  raid.title, raid.time, raid.size = clean(title), when, size
  while #raid.teams < nteams do raid.teams[#raid.teams + 1] = {} end
  while #raid.teams > nteams do table.remove(raid.teams) end
  C.TouchRaid(raid)
  return raid
end

function C.DeleteRaid(id)
  local t = now()
  DB.raids[id], DB.deleted[id] = nil, t
  send("D^" .. id .. "^" .. t)
  C.Refresh()
end

function C.Assign(raid, name, ti)
  local cur, idx = C.TeamOf(raid, name)
  if cur then table.remove(raid.teams[cur], idx) end
  if ti and raid.teams[ti] then table.insert(raid.teams[ti], name) end
  C.TouchRaid(raid)
end

function C.ClearTeams(raid)
  for ti in ipairs(raid.teams) do raid.teams[ti] = {} end
  C.TouchRaid(raid)
end

function C.AutoBalance(raid)
  local pool = {}
  for name, s in pairs(raid.signups) do
    if s.c == "T" or s.c == "H" or s.c == "M" or s.c == "R" then pool[#pool + 1] = name end
  end
  local function g(name) return C.Ilvl(name) or 0 end
  table.sort(pool, function(a, b) if g(a) ~= g(b) then return g(a) > g(b) end return a < b end)
  local teams, totals, placed = {}, {}, {}
  for ti in ipairs(raid.teams) do teams[ti] = {}; totals[ti] = 0 end
  local function count(ti, role)
    local n = 0
    for _, name in ipairs(teams[ti]) do if raid.signups[name].c == role then n = n + 1 end end
    return n
  end
  local function place(role, cap)
    for _, name in ipairs(pool) do
      if not placed[name] and raid.signups[name].c == role then
        local best
        for ti in ipairs(teams) do
          if #teams[ti] < raid.size and (not cap or count(ti, role) < cap) then
            if not best then best = ti
            elseif cap then
              local a, b = count(ti, role), count(best, role)
              if a < b or (a == b and totals[ti] < totals[best]) then best = ti end
            else
              if #teams[ti] < #teams[best] or (#teams[ti] == #teams[best] and totals[ti] < totals[best]) then best = ti end
            end
          end
        end
        if best then
          table.insert(teams[best], name)
          totals[best] = totals[best] + g(name)
          placed[name] = true
        end
      end
    end
  end
  place("T", C.Target(raid, "T"))
  place("H", C.Target(raid, "H"))
  place("M", nil)
  place("R", nil)
  raid.teams = teams
  C.TouchRaid(raid)
end

-- import from the guild site ---------------------------------------------------
-- Code format: CAS1~id~start~size~title~team;team~unplaced, players as
-- "Name Surname=R" where R is T, H, M, R, E (tentative) or A (absent).
-- Returns the raid and a summary, or nil and an error message.
function C.ImportCode(code)
  code = strtrim(code or "")
  code = string.gsub(code, "[\r\n]", "")
  local parts = { strsplit("~", code) }
  if parts[1] ~= "CAS1" or #parts < 7 then return nil, "That is not a Castillo team code. Copy it again from the site." end
  local id, when, size = parts[2], tonumber(parts[3]), tonumber(parts[4])
  if id == "" or not when or not size or size < 1 then return nil, "The code is damaged. Copy it again from the site." end
  if not C.rosterLoaded then return nil, "The guild roster has not loaded yet. Try again in a few seconds." end
  local byLower = {}
  for name in pairs(C.roster) do byLower[string.lower(name)] = name end
  local raid = DB.raids[id]
  DB.deleted[id] = nil
  if not raid then
    raid = { id = id, signups = {}, rev = 0 }
    DB.raids[id] = raid
  end
  raid.title, raid.time, raid.size, raid.teams = clean(parts[5]), when, size, {}
  local missing, placed, known, t = {}, 0, 0, now()
  local function take(entry)
    local name, role = string.match(entry, "^(.-)=(%a)$")
    if not name then return nil end
    local real = byLower[string.lower(strtrim(name))]
    if not real then missing[#missing + 1] = name return nil end
    if C.ROLES[role] then raid.signups[real] = { c = role, t = t } end
    known = known + 1
    return real
  end
  local ti = 0
  for teamStr in string.gmatch(parts[6] .. ";", "(.-);") do
    ti = ti + 1
    if ti <= 4 then
      raid.teams[ti] = {}
      for entry in string.gmatch(teamStr, "[^,]+") do
        local real = take(entry)
        if real and not C.TeamOf(raid, real) then table.insert(raid.teams[ti], real); placed = placed + 1 end
      end
    end
  end
  if #raid.teams == 0 then raid.teams[1] = {} end
  for entry in string.gmatch(parts[7], "[^,]+") do take(entry) end
  C.TouchRaid(raid)
  C_Timer.After(3, function() if DB.raids[id] then C.SendSignups(DB.raids[id]) end end)
  local msg = "Imported " .. raid.title .. ": " .. placed .. " players in " .. #raid.teams .. " team(s), " .. (known - placed) .. " more signed."
  if #missing > 0 then msg = msg .. "\nNot found in the guild, left out: " .. table.concat(missing, ", ") end
  return raid, msg
end

-- Raids the guild site wrote into SiteData.lua (site: Send to addon, then
-- /reload in game). Leaders get them imported once per send.
function C.SiteRaidCount()
  local d = CastilloSiteData
  return (type(d) == "table" and type(d.codes) == "table" and #d.codes) or 0
end

function C.ImportSiteData(force)
  local d = CastilloSiteData
  if C.SiteRaidCount() == 0 then return nil, "Nothing from the site yet. On the site press Send to addon, then type /reload here." end
  if not C.CanEdit(C.me) then return nil, "Only raid leaders can import." end
  if not force and (DB.siteImported or 0) >= (d.generated or 0) then return nil end
  local n, msgs = 0, {}
  for _, code in ipairs(d.codes) do
    local raid, msg = C.ImportCode(code)
    if raid then n = n + 1 end
    msgs[#msgs + 1] = msg
  end
  if n > 0 then DB.siteImported = d.generated or 0 end
  return n, table.concat(msgs, "\n")
end

-- sign-ups -------------------------------------------------------------------
local function applySignup(id, name, code, ts)
  if not name or not ts or not (C.ROLES[code] or code == "X") then return end
  if ts > now() + 600 then return end
  local raid = DB.raids[id]
  local target
  if raid then target = raid.signups
  elseif DB.deleted[id] then return
  else DB.orphans[id] = DB.orphans[id] or {}; target = DB.orphans[id] end
  local cur = target[name]
  if not cur or cur.t < ts then target[name] = { c = code, t = ts } end
end

function C.SignUp(raid, code)
  local t = now()
  raid.signups[C.me] = { c = code, t = t }
  send("S^" .. raid.id .. "^" .. code .. "^" .. t)
  C.Refresh()
end

-- gear -----------------------------------------------------------------------
local gearTimer = false
function C.ReportGear()
  gearTimer = false
  local ok, _, equipped = pcall(GetAverageItemLevel)
  if not ok or not equipped then return end
  local i = math.floor(equipped * 10 + 0.5)
  local cur = DB.gear[C.me]
  DB.gear[C.me] = { i = i, t = now() }
  if not cur or cur.i ~= i or not C.gearSent then C.gearSent = true; send("G^" .. i) end
end

local function sendGearTable()
  local items, t = {}, now()
  for name, g in pairs(DB.gear) do
    if g.t > t - 30 * 86400 and C.roster[name] then
      items[#items + 1] = name .. ":" .. g.i .. ":" .. string.format("%x", g.t)
    end
  end
  if #items > 0 then sendPacked(function() return "g^" end, items) end
end

-- leaders --------------------------------------------------------------------
local function sendLeaders()
  local items = {}
  for name in pairs(DB.leaders.names) do items[#items + 1] = name end
  table.sort(items)
  sendPacked(function(part) return "L^" .. DB.leaders.rev .. "^" .. part .. "^" end, items)
end

function C.SetLeader(name, on)
  DB.leaders.names[name] = on and true or nil
  DB.leaders.rev = math.max(now(), DB.leaders.rev + 1)
  sendLeaders()
  C.Refresh()
end

function C.SetOfficerRank(n)
  DB.officerRank = n
  DB.officerRev = math.max(now(), DB.officerRev + 1)
  send("O^" .. DB.officerRev .. "^" .. n)
  C.Refresh()
end

-- full sync ------------------------------------------------------------------
function C.SendSync()
  local me, t = C.me, now()
  local editor = C.CanEdit(me)
  if C.IsGM(me) and DB.officerRev > 0 then send("O^" .. DB.officerRev .. "^" .. DB.officerRank) end
  if C.IsOfficer(me) and DB.leaders.rev > 0 then sendLeaders() end
  for _, raid in pairs(DB.raids) do
    -- upcoming raids in full; the last ten days too, so attendance history spreads
    if raid.time > t - 10 * 86400 then
      if editor then C.SendRaid(raid); C.SendAttendance(raid) end
      if raid.time > t - 2 * 86400 then C.SendSignups(raid) end
    end
  end
  if editor then
    for id, ts in pairs(DB.deleted) do
      if ts > t - 30 * 86400 then send("D^" .. id .. "^" .. ts) end
    end
  end
  sendGearTable()
end

-- receiving ------------------------------------------------------------------
local handlers, pendingSync, fresh, buildingLeaders = {}, {}, {}, nil

handlers.H = function(sender)
  if pendingSync[sender] then return end
  pendingSync[sender] = true
  local editor = C.CanEdit(C.me)
  local delay = editor and (1 + math.random() * 2) or (5 + math.random() * 4)
  C_Timer.After(delay, function()
    if not pendingSync[sender] then return end
    pendingSync[sender] = nil
    send("A^" .. sender .. "^" .. (editor and "L" or "M"))
    C.SendSync()
  end)
end

-- Someone else is already answering that player: stay quiet.
handlers.A = function(sender, requester, kind)
  if not requester or not pendingSync[requester] then return end
  if kind == "L" and C.CanEdit(sender) then pendingSync[requester] = nil
  elseif kind == "M" and not C.CanEdit(C.me) then pendingSync[requester] = nil end
end

handlers.O = function(sender, rev, n)
  rev, n = tonumber(rev), tonumber(n)
  if not rev or not n or not C.IsGM(sender) or rev <= DB.officerRev then return end
  DB.officerRev, DB.officerRank = rev, n
end

handlers.L = function(sender, rev, part, names)
  rev, part = tonumber(rev), tonumber(part)
  if not rev or not part or not C.IsOfficer(sender) then return end
  if part == 1 then
    if rev <= DB.leaders.rev then buildingLeaders = nil return end
    DB.leaders = { rev = rev, names = {} }
    buildingLeaders = rev
  elseif buildingLeaders ~= rev then return end
  if names and names ~= "" then
    for name in string.gmatch(names, "[^,]+") do DB.leaders.names[name] = true end
  end
end

handlers.R = function(sender, id, rev, when, size, nteams, title)
  rev, when, size, nteams = tonumber(rev), tonumber(when), tonumber(size), tonumber(nteams)
  if not id or not rev or not when or not size or not nteams then return end
  if not C.CanEdit(sender) or nteams < 1 or nteams > 4 then return end
  if DB.deleted[id] then
    if DB.deleted[id] >= rev then return end
    DB.deleted[id] = nil -- re-created after the delete (imported again from the site)
  end
  local raid = DB.raids[id]
  if raid and raid.rev >= rev then return end
  if not raid then
    raid = { id = id, signups = DB.orphans[id] or {} }
    DB.orphans[id] = nil
    DB.raids[id] = raid
  end
  raid.rev, raid.time, raid.size, raid.title = rev, when, size, title or "Raid"
  raid.teams = {}
  for ti = 1, nteams do raid.teams[ti] = {} end
  fresh[id] = rev
end

handlers.T = function(sender, id, rev, ti, part, names)
  rev, ti, part = tonumber(rev), tonumber(ti), tonumber(part)
  local raid = id and DB.raids[id]
  if not raid or not rev or not ti or not part or not C.CanEdit(sender) then return end
  if fresh[id] ~= rev or raid.rev ~= rev or not raid.teams[ti] then return end
  if part == 1 then raid.teams[ti] = {} end
  if names and names ~= "" then
    for name in string.gmatch(names, "[^,]+") do table.insert(raid.teams[ti], name) end
  end
end

handlers.D = function(sender, id, ts)
  ts = tonumber(ts)
  if not id or not ts or not C.CanEdit(sender) then return end
  local raid = DB.raids[id]
  if raid and raid.rev > ts then return end
  DB.deleted[id], DB.raids[id], DB.orphans[id] = ts, nil, nil
end

handlers.S = function(sender, id, code, ts)
  applySignup(id, sender, code, tonumber(ts))
end

handlers.U = function(_, id, items)
  if not id or not items then return end
  for name, code, ts in string.gmatch(items, "([^,:]+):([^,:]+):([^,:]+)") do
    applySignup(id, name, code, tonumber(ts, 16))
  end
end

handlers.G = function(sender, i)
  i = tonumber(i)
  if i then DB.gear[sender] = { i = i, t = now() } end
end

handlers.g = function(_, items)
  if not items then return end
  for name, i, ts in string.gmatch(items, "([^,:]+):([^,:]+):([^,:]+)") do
    i, ts = tonumber(i), tonumber(ts, 16)
    local cur = DB.gear[name]
    if i and ts and ts <= now() + 600 and name ~= C.me and (not cur or cur.t < ts) then
      DB.gear[name] = { i = i, t = ts }
    end
  end
end

local function onMessage(text, sender)
  sender = norm(sender)
  if not sender or sender == C.me then return end
  if not C.roster[sender] then return end -- only guild members we can see in the roster
  local kind = string.sub(text, 1, 1)
  local h = handlers[kind]
  if not h then return end
  local ok, err = pcall(h, sender, select(2, strsplit("^", text)))
  if not ok and C.debug then print("Castillo: bad message", kind, err) end
  C.Refresh()
end

-- attendance -----------------------------------------------------------------
-- raid.att is the set of players actually seen in the raid group. Leaders record
-- it (button, every few minutes during the raid, and on each boss kill) and it
-- only grows, so two leaders recording at once simply add up. raid.attEpoch
-- changes when a leader resets it, which tells everyone to start over.
local function groupNames()
  local names, n = {}, GetNumGroupMembers() or 0
  if IsInRaid() then
    for i = 1, n do
      local name = unitFullName("raid" .. i)
      if name then names[#names + 1] = name end
    end
  else
    names[1] = C.me
    for i = 1, n - 1 do
      local name = unitFullName("party" .. i)
      if name then names[#names + 1] = name end
    end
  end
  return names
end

function C.HasAttendance(raid) return raid.att ~= nil and next(raid.att) ~= nil end

-- "P" present, "N" no-show (was in a team), "A" signed absent, nil not involved.
function C.AttStatus(raid, name)
  if raid.att and raid.att[name] then return "P" end
  if C.TeamOf(raid, name) then return "N" end
  local s = raid.signups[name]
  if s and s.c == "A" then return "A" end
  return nil
end

function C.RecordAttendance(raid)
  raid.att = raid.att or {}
  raid.attEpoch = raid.attEpoch or 1
  local added, total = {}, 0
  for _, name in ipairs(groupNames()) do
    total = total + 1
    if not raid.att[name] then raid.att[name] = true; added[#added + 1] = name end
  end
  if #added > 0 then
    sendPacked(function() return "P^" .. raid.id .. "^" .. raid.attEpoch .. "^" end, added)
    C.Refresh()
  end
  return #added, total
end

function C.ClearAttendance(raid)
  raid.att = {}
  raid.attEpoch = math.max(now(), (raid.attEpoch or 1) + 1)
  send("P^" .. raid.id .. "^" .. raid.attEpoch .. "^")
  C.Refresh()
end

function C.SendAttendance(raid)
  if not C.HasAttendance(raid) then return end
  local names = {}
  for name in pairs(raid.att) do names[#names + 1] = name end
  sendPacked(function() return "P^" .. raid.id .. "^" .. (raid.attEpoch or 1) .. "^" end, names)
end

-- The planned raid happening now: started up to 5 hours ago or starting within 30 minutes.
local function activeRaid()
  local t, best = now(), nil
  for _, raid in pairs(DB.raids) do
    if t > raid.time - 1800 and t < raid.time + 5 * 3600 then
      if not best or math.abs(raid.time - t) < math.abs(best.time - t) then best = raid end
    end
  end
  return best
end

-- Runs by itself for leaders who are in the raid group. It needs at least three
-- of the raid's signed or placed players in the group, so an unrelated run at
-- the same hour is not recorded by mistake.
function C.AutoAttendance()
  if not DB or not C.me or not IsInRaid() or not C.CanEdit(C.me) then return end
  local raid = activeRaid()
  if not raid then return end
  local known = 0
  for _, name in ipairs(groupNames()) do
    if raid.signups[name] or C.TeamOf(raid, name) then known = known + 1 end
  end
  if known < 3 then return end
  local first = not C.HasAttendance(raid)
  local added, total = C.RecordAttendance(raid)
  if first and added > 0 then
    print("|cffe3b558Castillo:|r recording attendance for " .. raid.title .. " (" .. total .. " in the raid so far).")
  end
end

handlers.P = function(sender, id, epoch, names)
  epoch = tonumber(epoch)
  local raid = id and DB.raids[id]
  if not raid or not epoch or not C.CanEdit(sender) then return end
  local cur = raid.attEpoch or 1
  if epoch < cur then return end
  if epoch > cur or not raid.att then raid.att = (epoch > cur) and {} or (raid.att or {}) end
  raid.attEpoch = epoch
  if names and names ~= "" then
    for name in string.gmatch(names, "[^,]+") do raid.att[name] = true end
  end
end

-- invites --------------------------------------------------------------------
local inviteQueue, inviteStarted, inviteFirst = {}, 0, false

local function inGroup(name)
  local n = GetNumGroupMembers() or 0
  if n == 0 then return false end
  local raid = IsInRaid()
  for i = 1, raid and n or (n - 1) do
    if unitFullName((raid and "raid" or "party") .. i) == name then return true end
  end
  return false
end

local function invite(name)
  if C_PartyInfo and C_PartyInfo.InviteUnit then pcall(C_PartyInfo.InviteUnit, name)
  elseif InviteUnit then pcall(InviteUnit, name) end
end

local function inviteTick()
  if #inviteQueue == 0 then return end
  if now() - inviteStarted > 120 then wipe(inviteQueue) return end
  local members = GetNumGroupMembers() or 0
  if IsInRaid() or (#inviteQueue + math.max(members, 1) <= 5) then
    for _, name in ipairs(inviteQueue) do invite(name) end
    wipe(inviteQueue)
    return
  elseif members >= 2 then
    if UnitIsGroupLeader("player") then
      if C_PartyInfo and C_PartyInfo.ConvertToRaid then pcall(C_PartyInfo.ConvertToRaid)
      elseif ConvertToRaid then pcall(ConvertToRaid) end
    end
  elseif not inviteFirst then
    inviteFirst = true
    for _ = 1, math.min(4, #inviteQueue) do invite(table.remove(inviteQueue, 1)) end
  end
  C_Timer.After(1.5, inviteTick)
end

-- Invites everyone in the team who is online and not already grouped.
function C.InviteTeam(raid, ti)
  wipe(inviteQueue)
  local skipped = 0
  for _, name in ipairs(raid.teams[ti] or {}) do
    local m = C.roster[name]
    if name ~= C.me and not inGroup(name) then
      if m and m.online then inviteQueue[#inviteQueue + 1] = name else skipped = skipped + 1 end
    end
  end
  print("|cffe3b558Castillo:|r inviting " .. #inviteQueue .. " player(s)" .. (skipped > 0 and (", " .. skipped .. " offline") or "") .. ".")
  inviteStarted, inviteFirst = now(), false
  inviteTick()
end

-- UI hook (UI.lua replaces this) ---------------------------------------------
function C.Refresh() if C.UI and C.UI.Refresh then C.UI.Refresh() end end

-- startup --------------------------------------------------------------------
local function initDB()
  CastilloDB = CastilloDB or {}
  DB = CastilloDB
  DB.raids = DB.raids or {}
  DB.deleted = DB.deleted or {}
  DB.gear = DB.gear or {}
  DB.orphans = DB.orphans or {}
  DB.leaders = DB.leaders or { rev = 0, names = {} }
  DB.officerRank = DB.officerRank or 1
  DB.officerRev = DB.officerRev or 0
  C.db = DB
  local t = now()
  for id, raid in pairs(DB.raids) do
    if not raid.time or raid.time < t - 120 * 86400 then DB.raids[id] = nil end
  end
  for id, ts in pairs(DB.deleted) do
    if ts < t - 60 * 86400 then DB.deleted[id] = nil end
  end
  wipe(DB.orphans)
end

-- a boss kill is a good moment to note who is here
local bossFrame = CreateFrame("Frame")
if pcall(bossFrame.RegisterEvent, bossFrame, "ENCOUNTER_END") then
  bossFrame:SetScript("OnEvent", function(_, _, _, _, _, _, success)
    if success == 1 or success == true then C.AutoAttendance() end
  end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("GUILD_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
f:SetScript("OnEvent", function(_, event, a1, a2, _, a4)
  if event == "CHAT_MSG_ADDON" then
    if a1 == PREFIX and DB and C.me then onMessage(a2, a4) end
  elseif event == "GUILD_ROSTER_UPDATE" then
    scanRoster()
    C.Refresh()
  elseif event == "PLAYER_EQUIPMENT_CHANGED" then
    if DB and C.me and not gearTimer then gearTimer = true; C_Timer.After(20, C.ReportGear) end
  elseif event == "PLAYER_LOGIN" then
    initDB()
    C.me = unitFullName("player")
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    C_Timer.NewTicker(0.25, pump)
    C_Timer.NewTicker(300, C.AutoAttendance)
    requestRoster()
    C_Timer.After(6, function()
      requestRoster()
      scanRoster()
      if IsInGuild() then
        send("H^" .. C.VERSION)
        C.ReportGear()
      end
    end)
    C_Timer.After(10, function()
      local n, msg = C.ImportSiteData(false)
      if n and n > 0 then print("|cffe3b558Castillo:|r new teams from the guild site.\n" .. msg) end
    end)
    -- Editors push their copy once after login, so members who were online
    -- while no editor was around catch up on raids and teams.
    C_Timer.After(30, function()
      if IsInGuild() and C.CanEdit(C.me) then C.SendSync() end
    end)
    print("|cffe3b558Castillo Guild Hall|r " .. C.VERSION .. " loaded. Type |cffffffff/castillo|r to open.")
  end
end)

SLASH_CASTILLO1 = "/castillo"
SLASH_CASTILLO2 = "/cas"
SlashCmdList["CASTILLO"] = function(arg)
  if arg == "debug" then C.debug = not C.debug; print("Castillo debug", C.debug and "on" or "off") return end
  if arg == "leader" then
    DB.testLeader = not DB.testLeader and true or nil
    print("|cffe3b558Castillo:|r leader test mode " .. (DB.testLeader and "ON. You see the leader tools, but other members' addons will ignore your raids until an officer adds you as a raid leader." or "off."))
    C.Refresh()
    return
  end
  if arg == "sync" then send("H^" .. C.VERSION); print("Castillo: asked the guild for the latest data.") return end
  if C.UI and C.UI.Toggle then C.UI.Toggle() end
end
