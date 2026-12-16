-- Praetor: scoreboard (TAB). Can be turned off in Settings to keep another
-- scoreboard; those can read Praetor's data through ply:GetRankDisplay(),
-- ply:GetRankColor(), ply:GetPraetorTag(), ply:GetPraetorTitle() and CAMI.
--
-- It changes with the gamemode:
--   standard  rank groups (Staff, VIP...), K/D, hours played
--   DarkRP    jobs, salary, wanted / arrested / gun license, money (staff only)
--   TTT       alive / missing / confirmed dead / spectators, karma, score;
--             roles are only shown when this client already knows them
--
-- From top to bottom: header (map, server, counters, "keep open"), the notice of the
-- server, numbers of the server, search + filters + the three views (list, compact,
-- cards), the players, and the bottom line (activity and links). On the right, the card
-- of the selected player with two pages: Profile and Actions. Everything is placed by
-- one layout function from the same measures, so columns, rows and cards line up.
local P = Praetor
local UI = P.UI
local C = UI.C
local S = P.S

local SB = P.Scoreboard or {}
P.Scoreboard = SB

function SB.Mode()
	if engine.ActiveGamemode() == "terrortown" and ScoreGroup then return "ttt" end
	-- the DarkRP TAB (jobs, police, wanted...) can be turned off in Settings
	if P.IsDarkRP() and P.Setting("scoreboard_darkrp") ~= false then return "darkrp" end
	return "standard"
end

-- a colour that can be read as text on the dark panels (jobs may be almost black)
local function readable(c)
	local l = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	if l >= 120 then return Color(c.r, c.g, c.b) end
	local k = (120 - l) / (255 - l)
	return Color(c.r + (255 - c.r) * k, c.g + (255 - c.g) * k, c.b + (255 - c.b) * k)
end

-- dark text on light colours, white on dark ones
local function inkOn(c)
	return (c.r * 0.299 + c.g * 0.587 + c.b * 0.114) > 150 and C.ink or color_white
end

-- DarkRP: is this player police? / the job table of a team
local function isCP(ply) return ply.isCP and ply:isCP() or false end
local function jobOf(t) return RPExtraTeams and RPExtraTeams[t] or nil end

local function rp(ply, var)
	return ply.getDarkRPVar and ply:getDarkRPVar(var) or nil
end

local function money(v)
	v = tonumber(v) or 0
	if DarkRP and DarkRP.formatMoney then return DarkRP.formatMoney(v) end
	return tostring(v)
end

local function lighten(c, k)
	return Color(math.min(255, c.r + k), math.min(255, c.g + k), math.min(255, c.b + k))
end

-- ------------------------------------------------------------------ TTT helpers

local TTT_GROUPS = {
	[1] = { key = "sb_ttt_terror", col = Color(122, 168, 98), order = 4 },
	[2] = { key = "sb_ttt_mia", col = Color(214, 160, 70), order = 3 },
	[3] = { key = "sb_ttt_dead", col = Color(200, 80, 80), order = 2 },
	[4] = { key = "sb_ttt_spec", col = Color(140, 130, 120), order = 1 },
}

local TTT_ROLE_COL = { traitor = Color(200, 60, 60), detective = Color(70, 120, 220), innocent = Color(90, 170, 80) }

-- the role this client is allowed to know: its name and colour (nil = unknown)
local function tttRole(ply)
	if not ply.GetRole then return nil end
	local me = LocalPlayer()
	local found = ply.search_result ~= nil or ply:GetNWBool("body_found", false)
	-- TTT2: every role has its own name and colour; ROLE_NONE = not known here
	if TTT2 and ply.GetSubRoleData then
		local rd = ply:GetSubRoleData()
		if not rd or (ROLE_NONE ~= nil and rd.index == ROLE_NONE) then return nil end
		if rd.index == ROLE_INNOCENT and ply ~= me and not found then return nil end
		local name = rd.name or "?"
		if LANG and LANG.TryTranslation then name = LANG.TryTranslation(name) end
		local col = (ply.GetRoleColor and ply:GetRoleColor()) or rd.color or C.muted
		return name, Color(col.r, col.g, col.b)
	end
	if ply.IsDetective and ply:IsDetective() then return P.L("role_detective"), TTT_ROLE_COL.detective end
	if ply.IsTraitor and ply:IsTraitor() then return P.L("role_traitor"), TTT_ROLE_COL.traitor end
	-- "innocent" is also what an unknown role looks like on this client: only
	-- your own (once the round started) or the one of a found body is real
	local started = GetRoundState and (GetRoundState() == ROUND_ACTIVE or GetRoundState() == ROUND_POST)
	if (ply == me and started and ply:IsTerror()) or found then
		if ROLE_INNOCENT and ply:GetRole() == ROLE_INNOCENT then return P.L("role_innocent"), TTT_ROLE_COL.innocent end
	end
	return nil
end

local function tttKarma() return GetGlobalBool("ttt_karma", false) end

-- TTT's own scoreboard tags, with the same fields, so TTT also shows them under
-- the crosshair; they only exist on this client and are cleared every round
local TTT_TAGS = {
	{ txt = "sb_tag_friend", key = "ttt_tag_friend", color = Color(0, 200, 0) },
	{ txt = "sb_tag_susp", key = "ttt_tag_susp", color = Color(230, 200, 0) },
	{ txt = "sb_tag_avoid", key = "ttt_tag_avoid", color = Color(255, 150, 0) },
	{ txt = "sb_tag_kill", key = "ttt_tag_kill", color = Color(230, 50, 50) },
	{ txt = "sb_tag_miss", key = "ttt_tag_miss", color = Color(130, 190, 130) },
}
local function tttTag(ply)
	local t = ply.sb_tag
	if not istable(t) or not t.txt then return nil end
	for _, d in ipairs(TTT_TAGS) do if d.txt == t.txt then return d end end
	return nil
end

-- round state and time left, like TTT's HUD (in haste mode only traitors see
-- the real end of the round)
local function tttClock()
	if not GetRoundState then return nil end
	local st = GetRoundState()
	if st ~= ROUND_PREP and st ~= ROUND_ACTIVE and st ~= ROUND_POST then return P.L("sb_ttt_wait") end
	local left = GetGlobalFloat("ttt_round_end", 0) - CurTime()
	local key = st == ROUND_PREP and "sb_ttt_prep" or st == ROUND_POST and "sb_ttt_post" or "sb_ttt_active"
	if st == ROUND_ACTIVE and HasteMode and HasteMode() then
		local me = LocalPlayer()
		if not (IsValid(me) and me.IsActiveTraitor and me:IsActiveTraitor()) then
			local haste = GetGlobalFloat("ttt_haste_end", 0) - CurTime()
			if haste < 0 then return P.L("sb_ttt_overtime") end
			left = haste
		end
	end
	left = math.max(0, math.floor(left))
	return P.L(key) .. "  " .. string.format("%d:%02d", math.floor(left / 60), left % 60)
end

-- health and money of others are only shown where it gives nothing away
local function canSeeDetails(ply)
	if ply == LocalPlayer() then return true end
	if SB.Mode() == "ttt" then
		local me = LocalPlayer()
		return P.MyHas("view_sheet") and (not me.IsTerror or not me:IsTerror())
	end
	return true
end

-- ------------------------------------------------------------------ state

local viewVar = CreateClientConVar("praetor_tab_view", "list", true, false, "View of the Praetor TAB: list, compact or cards")
local VIEWS = { { "list", "rows" }, { "compact", "compact" }, { "cards", "grid" } }
SB.filter = SB.filter or "all"
SB.query = ""
SB.page = SB.page or "profile"

local function view()
	local v = viewVar:GetString()
	return (v == "compact" or v == "cards") and v or "list"
end

-- The two models of the TAB: "window" (the framed board) and "open" (no window: the list over
-- the blurred game, and the card only comes when a player is clicked). The owner picks one in
-- Settings and each player can choose another for themselves.
local styleVar = CreateClientConVar("praetor_tab_style", "auto", true, false, "Model of the Praetor TAB: auto (the server's), window or open")
function SB.Style()
	local v = styleVar:GetString()
	if v ~= "window" and v ~= "open" then v = P.Setting("scoreboard_style") end
	return v == "open" and "open" or "window"
end
local OPEN = false -- the model of the board that is on the screen now
local function glass(a) return Color(10, 8, 18, a) end
local function edge(a) return Color(255, 255, 255, a or 30) end

-- players the board knows about (one looking at the ban screen is not on it)
local function everyone()
	local out = {}
	for _, p in ipairs(player.GetAll()) do if not p:GetNW2Bool("pr_banscreen") then out[#out + 1] = p end end
	return out
end

-- TTT: alive as far as this client may know
local function aliveHere(p)
	if SB.Mode() == "ttt" then return ScoreGroup(p) == (GROUP_TERROR or 1) end
	return p:Alive()
end

local FILTERS = {
	{ "all", function() return true end },
	{ "staff", function(p) return P.IsStaff(p) end },
	{ "alive", aliveHere },
	{ "police", function(p) return isCP(p) end, mode = "darkrp" },
	{ "wanted", function(p) return rp(p, "wanted") and true or false end, mode = "darkrp", hide = true },
	{ "friends", function(p) return p ~= LocalPlayer() and p:GetFriendStatus() == "friend" end, hide = true },
}
local function filterOf(id)
	for _, f in ipairs(FILTERS) do if f[1] == id then return f end end
	return FILTERS[1]
end

local function matches(p, q)
	if q == "" then return true end
	local r = P.RankOf(p)
	local hay = table.concat({ p:Nick(), UI.PlainName(p:Nick()), p:SteamID() or "", p:SteamID64() or "", team.GetName(p:Team()) or "", rp(p, "job") or "", r and (r.display or r.name) or p:GetUserGroup() }, "\n"):lower()
	return hay:find(q, 1, true) ~= nil or (P.FoldName(q) ~= "" and P.FoldName(p:Nick()):find(P.FoldName(q), 1, true) ~= nil)
end

-- ------------------------------------------------------------------ columns (right to left)
-- id, title, width, what it shows (text, colour, font), what it sorts by; paint = its own drawing

local function pingCol(v) return v > 150 and C.crimsonL or v > 80 and C.amber or C.laurel end

-- four little signal bars; fewer and redder with a worse ping
local function signal(x, y, v, bot)
	local lit = bot and 0 or v > 220 and 1 or v > 150 and 2 or v > 80 and 3 or 4
	local c = pingCol(v)
	for i = 1, 4 do
		local bh = S(3) + i * S(2.5)
		UI.Round(x + (i - 1) * S(5), y - bh, S(4), bh, 1, i <= lit and c or C.line)
	end
end

local function columns()
	local mode = SB.Mode()
	local function kd(p) return p:Deaths() > 0 and p:Frags() / p:Deaths() or p:Frags() end
	local cols = {
		{ "ping", "sb_ping", S(78), nil, function(p) return -p:Ping() end, paint = function(p, x, w, h)
			local v = p:Ping()
			signal(x + w / 2 - S(28), h / 2 + S(7), v, p:IsBot())
			UI.Text(p:IsBot() and "BOT" or v, "Praetor.SmallB", x + w / 2 + S(28), h / 2, p:IsBot() and C.dim or C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end },
	}
	if mode == "ttt" then
		cols[2] = { "deaths", "sb_deaths", S(64), function(p) return p:Deaths() end, function(p) return p:Deaths() end }
		cols[3] = { "score", "sb_score", S(64), function(p) return p:Frags() end, function(p) return p:Frags() end }
		if tttKarma() then
			local function karma(p) return p.GetBaseKarma and math.Round(p:GetBaseKarma()) or 0 end
			cols[4] = { "karma", "sb_karma", S(70), function(p)
				local k = karma(p)
				return k, k < 600 and C.crimsonL or k < 850 and C.amber or C.text
			end, karma }
		end
		return cols
	end
	cols[2] = { "hours", "sb_hours", S(76), function(p) return P.FormatHours(P.PlayTime(p)), C.muted, "Praetor.Small" end, function(p) return P.PlayTime(p) end }
	cols[3] = { "kd", "sb_kd", S(84), function(p) return p:Frags() .. " / " .. p:Deaths() end, kd }
	if mode == "darkrp" then
		-- the job is the group title, so the column shows the salary
		cols[4] = { "salary", "sb_salary_col", S(96), function(p) return money(rp(p, "salary") or 0), C.laurel, "Praetor.SmallB" end, function(p) return tonumber(rp(p, "salary")) or 0 end }
	end
	return cols
end

-- the measures of a row, the same for the titles of the columns, so they line up
local STATE_W = 92
local function layout(w)
	local L = { cols = {} }
	local cx = w - S(10)
	for i, c in ipairs(SB.cols or {}) do
		cx = cx - c[3]
		L.cols[i] = cx -- left edge
	end
	L.stateR = cx - S(4)
	L.stateL = L.stateR - S(STATE_W)
	L.nameX = S(OPEN and 68 or 60)
	L.nameW = math.Clamp(math.floor(w * (OPEN and 0.36 or 0.30)), S(130), S(OPEN and 520 or 250))
	-- the rank column needs room for one badge (DarkRP has more columns): the
	-- names get narrower first; on very narrow windows the rank goes under the name
	local room = L.stateL - S(6) - L.nameX - S(10)
	if room - L.nameW < S(130) then L.nameW = math.max(S(110), room - S(130)) end
	L.badgeX = L.nameX + L.nameW + S(10)
	L.badgeW = math.max(0, L.stateL - L.badgeX - S(6))
	return L
end

-- ------------------------------------------------------------------ groups

local function groupKey(ply, mode, grouping)
	if SB.Pinned(ply) then return "p" end
	if mode == "ttt" then return "t" .. (ScoreGroup(ply) or 4) end
	if grouping == "job" and mode == "darkrp" then return "j" .. ply:Team() end
	if grouping == "group" then
		local g = P.RankGroupOf(ply:GetUserGroup())
		return "g" .. (g and g.id or "")
	end
	if grouping == "rank" then return "r" .. ply:GetUserGroup() end
	return "all"
end

local function sortCol()
	if not SB.sort then return nil end
	if SB.sort.id == "name" then return { "name", "col_name", 0, nil, function(p) return p:Nick():lower() end } end
	for _, c in ipairs(SB.cols or {}) do if c[1] == SB.sort.id then return c end end
	return nil
end

local function buildGroups()
	local mode = SB.Mode()
	local sc = sortCol()
	local grouping = P.Setting("scoreboard_group") or "group"
	if mode == "darkrp" then grouping = "job" elseif sc and mode == "standard" then grouping = "none" end
	local gOrder = {}
	for i, g in ipairs(P.SortedRankGroups()) do gOrder[g.id] = 1000 - i end
	local groups, byKey = {}, {}
	local test, q = filterOf(SB.filter)[2], P.Trim(SB.query):lower()
	for _, ply in ipairs(everyone()) do
		if test(ply) and matches(ply, q) then
			local key = groupKey(ply, mode, grouping)
			local g = byKey[key]
			if not g then
				g = { key = key, players = {} }
				local kind, rest = key:sub(1, 1), key:sub(2)
				if kind == "p" then
					g.title, g.col, g.icon, g.order = P.L("sb_pinned"), C.amber, "pin", 1e6
				elseif kind == "t" then
					local info = TTT_GROUPS[tonumber(rest)] or TTT_GROUPS[4]
					g.title, g.col, g.order = P.L(info.key), info.col, info.order
				elseif kind == "j" then
					g.title = team.GetName(ply:Team())
					g.col = team.GetColor(ply:Team())
					g.order = -ply:Team()
					g.team = ply:Team()
				elseif kind == "g" then
					local rg = P.RankGroups[rest]
					if rg then
						g.title, g.col, g.icon, g.order, g.staff = rg.name, P.ReadColor(rg.col, C.bronzeL), rg.icon, gOrder[rest] or 0, rg.staff
					else
						g.title, g.col, g.order = P.L("sb_players"), C.lineL, -1
					end
				elseif kind == "r" then
					local r = P.RankOf(ply)
					g.style, g.icon = UI.RankStyle(ply:GetUserGroup())
					g.order = (r and r.immunity or 0) + (P.IsOwner(ply) and 1000 or 0)
				else
					g.title, g.col, g.order = P.L("sb_players"), C.bronzeL, 0
				end
				byKey[key] = g
				groups[#groups + 1] = g
			end
			g.players[#g.players + 1] = ply
		end
	end
	table.sort(groups, function(a, b)
		if a.order ~= b.order then return a.order > b.order end
		return a.key < b.key
	end)
	for _, g in ipairs(groups) do
		local val = {}
		for _, p in ipairs(g.players) do
			if sc then val[p] = sc[5](p) elseif mode == "ttt" then val[p] = p:Frags() else val[p] = P.Authority(p) end
		end
		local up = sc and SB.sort.up
		if sc and sc[1] == "name" then up = not up end
		table.sort(g.players, function(a, b)
			if val[a] ~= val[b] then
				if up then return val[a] < val[b] end
				return val[a] > val[b]
			end
			local x, y = a:Nick():lower(), b:Nick():lower()
			if x ~= y then return x < y end
			return a:EntIndex() < b:EntIndex()
		end)
	end
	return groups
end

-- ------------------------------------------------------------------ pieces shared by the views

local MEDAL = { Color(255, 206, 84), Color(206, 212, 228), Color(224, 150, 92) }
local function medal(ply, x, y, r)
	local n = SB.Podium[ply]
	if not n then return end
	local c = MEDAL[n]
	UI.Round(x - r - S(1), y - r - S(1), r * 2 + S(2), r * 2 + S(2), r + S(1), C.ink)
	UI.Round(x - r, y - r, r * 2, r * 2, r, c)
	UI.Text(n, "Praetor.Tiny", x, y, C.ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function drawFlag(ply, x, cy)
	local m = SB.Flag(ply)
	if not m then return 0 end
	surface.SetMaterial(m)
	surface.SetDrawColor(255, 255, 255)
	surface.DrawTexturedRect(math.floor(x), math.floor(cy - 5), 16, 11)
	return 16 + S(6)
end

-- the colours and the state shared by rows and tiles
local function look(ply, mode)
	local roleName, roleCol
	if mode == "ttt" then roleName, roleCol = tttRole(ply) end
	local stripe = roleCol or (mode == "darkrp" and team.GetColor(ply:Team())) or (ply == LocalPlayer() and C.bronzeL) or nil
	local nameCol = lighten(roleCol or ply:GetRankColor(), 30)
	-- TTT: players out of the round (dead, spectators) are a little dimmer
	if mode == "ttt" and not aliveHere(ply) then nameCol = Color(nameCol.r, nameCol.g, nameCol.b, 150) end
	return stripe, nameCol, roleName
end

local function stateIcons(ply, mode)
	local out = {}
	local function add(n, c) out[#out + 1] = { n, c } end
	if mode == "darkrp" then
		if rp(ply, "Arrested") then add("jail") end
		if rp(ply, "wanted") then add("wanted", math.floor(RealTime() * 3) % 2 == 0 and color_white or Color(255, 255, 255, 60)) end
		if rp(ply, "HasGunlicense") then add("permit") end
		if isCP(ply) then add("police") end
	end
	if mode == "ttt" and ply:GetNW2Int("pr_slaynr", 0) > 0 then add("skull", C.crimsonL) end
	if P.OnDuty(ply) then add("shield") end
	if ply:IsSpeaking() then add("mic", C.laurel) end
	if ply ~= LocalPlayer() and ply:IsMuted() then add("mic_no") end
	if SB.ChatHidden(ply) then add("bubble_no") end
	if ply:GetNW2Bool("pr_lag", false) then add("warn", C.crimsonL)
	elseif bit.band(ply:GetNW2Int("pr_st", 0), 1) ~= 0 then add("eye_no")
	elseif P.IsAFK(ply) then add("afk") end
	if ply ~= LocalPlayer() and ply:GetFriendStatus() == "friend" then add("heart") end
	return out
end

local function hoverAnim(s, ply) s.anim = UI.Lerp(s.anim or 0, (s:IsHovered() or SB.selected == ply) and 1 or 0, 14) return SB.selected == ply end
local function plate(s, w, h, sel)
	if OPEN then
		-- dark glass with a thin edge; yours and the one you picked are lit
		local lit = sel or s.ply == LocalPlayer()
		local a = s.anim
		local fill = sel and Color(46, 32, 92, 232) or Color(10 + 22 * a, 8 + 16 * a, 18 + 42 * a, 218 + 14 * a)
		UI.Round(0, 0, w - S(3), h, S(12), fill, lit and C.bronzeL or edge(26 + 44 * a), lit and UI.BW() or 1)
		return w - S(3), h
	end
	-- comic piece: a hard shadow shows on hover / selection
	local off = S(3)
	if s.anim > 0.02 then UI.Round(off, off, w - off, h - off, S(12), Color(C.ink.r, C.ink.g, C.ink.b, 210 * s.anim)) end
	local fill = sel and Color(48, 36, 88, 235) or P.LerpColor(s.anim, Color(C.panel2.r, C.panel2.g, C.panel2.b, 205), Color(C.hover.r, C.hover.g, C.hover.b, 230))
	UI.Round(0, 0, w - off, h - off, S(12), fill, sel and C.bronze or P.LerpColor(s.anim, C.line, C.lineL))
	return w - off, h - off
end

-- ------------------------------------------------------------------ row (list and compact views)

local ROW_H, COMPACT_H = 46, 34

local function makeRow(parent, ply, onSelect, compact)
	local rowH = S(compact and COMPACT_H or ROW_H)
	local avS = S(compact and 24 or 34)
	local avX, under = S(16) + (S(34) - avS) / 2, S(3)
	if OPEN then
		rowH, avS, under = S(compact and 40 or 56), S(compact and 28 or 40), 0
		avX = S(14) + (S(40) - avS) / 2
	end
	local row = vgui.Create("DButton", parent)
	row:SetText("")
	row:SetTall(rowH)
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, S(OPEN and (compact and 4 or 8) or (compact and 2 or 4)))
	row.ply = ply
	local av = UI.FramedAvatar(row, avS, ply)
	av:SetPos(avX, math.floor((rowH - under - avS) / 2))
	av:SetMouseInputEnabled(false)
	row.OnCursorEntered = function() UI.Sound("hover") end
	row.PaintOver = function(_, _, h)
		if IsValid(ply) then medal(ply, avX + avS - S(2), (h - under) / 2 + avS / 2 - S(2), S(compact and 6 or 7)) end
	end
	row.Paint = function(s, w, h)
		if not IsValid(ply) then return end
		local mode = SB.Mode()
		w, h = plate(s, w, h, hoverAnim(s, ply))
		local stripe, nameCol = look(ply, mode)
		if OPEN and not stripe and SB.selected == ply then stripe = C.bronzeL end
		if stripe and OPEN then UI.Round(0, math.floor(h * 0.27), S(4), math.floor(h * 0.46), S(2), stripe)
		elseif stripe then UI.Round(S(6), S(8), S(4), h - S(16), S(2), stripe) end

		local L = layout(w)
		local bh = S(compact and 20 or 22)
		local style, icon = UI.PlayerRankStyle(ply)
		local bw = UI.BadgeWidth(style, icon, "Praetor.Tag", bh)
		local rankBelow = bw > L.badgeW
		-- name (after the flag) and, below it, the title, the TTT tag, and the rank when
		-- its column has no room
		local title = ply:GetPraetorTitle()
		local myTag = mode == "ttt" and tttTag(ply) or nil
		local two = not compact and (title or rankBelow or myTag)
		local ny = two and h / 2 - S(OPEN and 10 or 9) or h / 2
		local fx = drawFlag(ply, L.nameX, ny)
		UI.Name(ply:Nick(), compact and "Praetor.SmallB" or OPEN and "Praetor.H2" or "Praetor.BodyB", L.nameX + fx, ny, nameCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, L.nameW - fx)
		if two then
			local x, sy = L.nameX, h / 2 + S(OPEN and 13 or 11)
			local right = L.nameX + L.nameW
			if myTag then
				local tt = P.Upper(P.L(myTag.key))
				surface.SetFont("Praetor.Tiny")
				local tw = surface.GetTextSize(tt)
				UI.Round(x, sy - S(4), S(8), S(8), S(4), myTag.color)
				UI.Text(tt, "Praetor.Tiny", x + S(12), sy, myTag.color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				x = x + S(12) + tw + S(10)
			end
			if rankBelow and style then
				local iw = icon and 14 + S(4) or 0
				local rw = UI.StyleWidth(style, "Praetor.Tiny")
				if x + iw + rw <= right then
					if icon then UI.Icon(icon, x, sy - 7, 14) end
					UI.DrawStyle(style, "Praetor.Tiny", x + iw, sy, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					x = x + iw + rw + S(10)
				end
			end
			if title and x + UI.StyleWidth(title, "Praetor.Tiny") <= right then
				UI.DrawStyle(title, "Praetor.Tiny", x, sy, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end

		-- badges: rank (owner badge for owners) then the custom tag, only what fits
		local bx, by = L.badgeX, math.floor((h - bh) / 2)
		if not rankBelow then
			UI.Badge(style, icon, "Praetor.Tag", bx, by, bh)
			bx = bx + bw + S(6)
		end
		local tag = ply:GetPraetorTag()
		if tag and bx + UI.BadgeWidth(tag, tag.icon, "Praetor.Tag", bh) <= L.badgeX + L.badgeW then
			UI.Badge(tag, tag.icon, "Praetor.Tag", bx, by, bh)
		end

		-- state icons, right aligned in their own slot
		local ix = L.stateR
		for _, e in ipairs(stateIcons(ply, mode)) do
			if ix - 16 < L.stateL then break end
			UI.Icon(e[1], ix - 16, (h - 16) / 2, 16, e[2])
			ix = ix - 16 - S(6)
		end

		-- columns, centred like their titles
		for i, c in ipairs(SB.cols or {}) do
			if c.paint then
				c.paint(ply, L.cols[i], c[3], h)
			else
				local val, vcol, font = c[4](ply)
				font = font or (compact and "Praetor.SmallB" or "Praetor.BodyB")
				UI.Text(UI.Fit(tostring(val), font, c[3] - S(8)), font, L.cols[i] + c[3] / 2, h / 2, vcol or C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end
	row.DoClick = function() onSelect(ply) UI.Sound("click") end
	row.DoRightClick = function() if P.PlayerMenu then P.PlayerMenu(ply) end end
	return row
end

-- ------------------------------------------------------------------ tile (cards view)

local TILE_W, TILE_H = 170, 158

local function makeTile(parent, ply, onSelect)
	local t = vgui.Create("DButton", parent)
	t:SetText("")
	t:SetSize(S(TILE_W), S(TILE_H))
	t.ply = ply
	local avS = S(54)
	local av = UI.FramedAvatar(t, avS, ply)
	av:SetMouseInputEnabled(false)
	t.PerformLayout = function(_, w) av:SetPos(math.floor((w - S(3) - avS) / 2), S(14)) end
	t.OnCursorEntered = function() UI.Sound("hover") end
	t.PaintOver = function(_, w) if IsValid(ply) then medal(ply, (w - S(3)) / 2 + avS / 2 - S(2), S(14) + avS - S(4), S(9)) end end
	t.Paint = function(s, w, h)
		if not IsValid(ply) then return end
		local mode = SB.Mode()
		w, h = plate(s, w, h, hoverAnim(s, ply))
		local stripe, nameCol = look(ply, mode)
		local band = stripe or C.lineL
		draw.RoundedBoxEx(S(10), UI.BW(), UI.BW(), w - UI.BW() * 2, S(34), Color(band.r, band.g, band.b, 46), true, true, false, false)
		drawFlag(ply, S(10), S(18))
		local ix = w - S(10)
		for i, e in ipairs(stateIcons(ply, mode)) do
			if i > 2 then break end
			UI.Icon(e[1], ix - 16, S(18) - 8, 16, e[2])
			ix = ix - 16 - S(4)
		end
		local y = S(14) + avS + S(6)
		local nh = UI.FontH("Praetor.BodyB")
		UI.Name(ply:Nick(), "Praetor.BodyB", w / 2, y, nameCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, w - S(20))
		y = y + nh + S(3)
		local style, icon = UI.PlayerRankStyle(ply)
		local bw = UI.BadgeWidth(style, icon, "Praetor.Tiny", S(18))
		if mode == "darkrp" then
			UI.Text(UI.Fit(rp(ply, "job") or team.GetName(ply:Team()), "Praetor.Small", w - S(20)), "Praetor.Small", w / 2, y + S(9), readable(team.GetColor(ply:Team())), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif bw <= w - S(16) then
			UI.Badge(style, icon, "Praetor.Tiny", math.floor((w - bw) / 2), y, S(18))
		end
		-- foot: score on the left, ping on the right
		local fy = h - S(16)
		UI.Rect(S(10), h - S(30), w - S(20), 1, C.line)
		local left = mode == "ttt" and (ply:Frags() .. " " .. P.L("sb_pts")) or (ply:Frags() .. " / " .. ply:Deaths())
		UI.Text(UI.Fit(left, "Praetor.SmallB", w / 2 - S(12)), "Praetor.SmallB", S(12), fy, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		UI.Text(ply:IsBot() and "BOT" or ply:Ping(), "Praetor.SmallB", w - S(12), fy, ply:IsBot() and C.dim or C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		signal(w - S(62), fy + S(6), ply:Ping(), ply:IsBot())
	end
	t.DoClick = function() onSelect(ply) UI.Sound("click") end
	t.DoRightClick = function() if P.PlayerMenu then P.PlayerMenu(ply) end end
	return t
end

-- ------------------------------------------------------------------ player card

local function bar(x, y, w, h, frac, col)
	UI.Round(x, y, w, h, h / 2, C.bg, C.line)
	frac = math.Clamp(frac, 0, 1)
	local bw = UI.BW()
	if frac > 0 then UI.Round(x + bw, y + bw, math.max(h - bw * 2, (w - bw * 2) * frac), h - bw * 2, (h - bw * 2) / 2, col) end
end

-- "3h 20m" / "12m"
local function fmtTime(secs)
	secs = math.max(0, math.floor(secs))
	local d, h, m = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60)
	if d > 0 then return d .. "d " .. h .. "h" end
	if h > 0 then return h .. "h " .. m .. "m" end
	return m .. "m"
end

local function sessionOf(ply)
	local j = ply:GetNW2Float("pr_join", -1)
	return j >= 0 and CurTime() - j or nil
end

-- 4 small tiles under the name: { label, value, colour }
local function cardTiles(ply)
	local mode = SB.Mode()
	local ses = sessionOf(ply)
	local here = { P.L("sb_session"), ses and fmtTime(ses) or "-" }
	if mode == "darkrp" then
		local mine = ply == LocalPlayer() or P.MyHas("view_sheet")
		local m = rp(ply, "money")
		return {
			{ P.L("sb_job"), rp(ply, "job") or team.GetName(ply:Team()), readable(team.GetColor(ply:Team())) },
			{ P.L("sb_salary"), money(rp(ply, "salary") or 0), C.laurel },
			mine and m and { P.L("sb_money"), money(m), C.bronzeL } or { P.L("sb_hours"), P.FormatHours(P.PlayTime(ply)) },
			here,
		}
	elseif mode == "ttt" then
		local r, rc = tttRole(ply)
		return {
			{ P.L("sb_role"), r or P.L("sb_role_unknown"), rc or C.muted },
			{ P.L("sb_karma"), (tttKarma() and ply.GetBaseKarma) and math.Round(ply:GetBaseKarma()) or "-" },
			{ P.L("sb_score"), ply:Frags() },
			here,
		}
	end
	return {
		{ P.L("sb_hours"), P.FormatHours(P.PlayTime(ply)) },
		here,
		{ P.L("sb_kd"), ply:Frags() .. " / " .. ply:Deaths() },
		{ P.L("pl_authority"), P.IsOwner(ply) and P.L("owner") or P.Authority(ply), P.IsOwner(ply) and C.amber or nil },
	}
end

-- small chips for the state of the player
local function cardChips(ply)
	local out = {}
	if SB.Mode() == "darkrp" then
		if rp(ply, "wanted") then out[#out + 1] = { P.L("sb_wanted"), C.crimsonL } end
		if rp(ply, "Arrested") then out[#out + 1] = { P.L("sb_arrested"), C.amber } end
		if rp(ply, "HasGunlicense") then out[#out + 1] = { P.L("sb_license"), C.laurel } end
	end
	if SB.Mode() == "ttt" then
		local n = ply:GetNW2Int("pr_slaynr", 0)
		if n > 0 then out[#out + 1] = { P.L("sb_slaynr", { V = n }), C.crimsonL, "skull" } end
		if ply:GetNW2Bool("pr_fspec", false) then out[#out + 1] = { P.L("sb_ttt_specmode"), C.muted, "eye" } end
	end
	if P.OnDuty(ply) then out[#out + 1] = { P.L("on_duty"), C.bronzeL, "shield" } end
	-- what the player is doing now (the same as over the head), with the time
	local main = P.Status and P.Status(ply)
	local MAIN = { lag = true, out = true, afk = true, console = true, pause = true, spawn = true, context = true, f4 = true, tab = true, menu = true, camera = true, arrested = true, jail = true }
	for _, it in ipairs(main or {}) do
		if MAIN[it[1]] then out[#out + 1] = { it[2], it[4], it[3] } break end
	end
	if ply ~= LocalPlayer() and ply:GetFriendStatus() == "friend" then out[#out + 1] = { P.L("sb_friend"), C.laurel, "heart" } end
	return out
end

-- puts the whole body in the picture: the camera distance comes from the model
-- height and the panel's real vertical field of view
local function frameModel(mdl)
	local ent = mdl.Entity
	if not IsValid(ent) then return end
	local mn, mx = ent:GetRenderBounds()
	local height = math.Clamp(mx.z - mn.z, 30, 110)
	local midZ = mn.z + height / 2
	local w, h = mdl:GetSize()
	local fov = 30
	mdl:SetFOV(fov)
	local vt = math.tan(math.rad(fov / 2)) * math.min(h / math.max(1, w), 0.75)
	local dist = (height / 2 * 1.16) / math.max(0.05, vt)
	mdl:SetLookAt(Vector(0, 0, midZ))
	mdl:SetCamPos(Vector(dist, 0, midZ + height * 0.06))
end

-- is this TAB a new press (and not the one that opened the board)?
local function newTab()
	return not SB.held and RealTime() - (SB.keptAt or 0) > 0.25
end

-- typing needs the keyboard, and the TAB key is being held: the board stays open
-- (like with the padlock) while a text box is used
local function typing(e)
	local old = e.OnMousePressed
	e.OnMousePressed = function(s, code)
		SB.Keep(true)
		if IsValid(SB.frame) then SB.frame:SetKeyboardInputEnabled(true) end
		s:RequestFocus()
		if old then old(s, code) end
	end
	local oldKey = e.OnKeyCodeTyped
	e.OnKeyCodeTyped = function(s, code)
		if code == KEY_TAB then if newTab() then SB.Close() end return true end
		if oldKey then return oldKey(s, code) end
	end
	local oldLose = e.OnLoseFocus
	e.OnLoseFocus = function(s)
		if oldLose then oldLose(s) end
		-- give the movement keys back once nothing is being typed
		timer.Simple(0.05, function()
			if not IsValid(SB.frame) then return end
			local f = vgui.GetKeyboardFocus()
			if not IsValid(f) or f == SB.frame then SB.frame:SetKeyboardInputEnabled(false) end
		end)
	end
end

-- a drag bar from 0 to 1
local function slider(parent, icon, get, set)
	local b = vgui.Create("DPanel", parent)
	b:SetCursor("hand")
	local function at(s)
		local x = s:CursorPos()
		set(math.Clamp((x - S(26)) / math.max(1, s:GetWide() - S(26) - S(44)), 0, 1))
	end
	b.OnMousePressed = function(s, code) if code == MOUSE_LEFT then s.drag = true s:MouseCapture(true) at(s) end end
	b.OnMouseReleased = function(s) s.drag = false s:MouseCapture(false) end
	b.Think = function(s) if s.drag then at(s) end end
	b.Paint = function(s, w, h)
		local v = get()
		UI.Icon(v > 0 and icon or icon .. "_no", 0, (h - 18) / 2, 18)
		local bx, bw = S(26), w - S(26) - S(44)
		bar(bx, h / 2 - S(4), bw, S(8), v, C.bronze)
		local kx = bx + S(6) + (bw - S(12)) * v
		UI.Round(kx - S(7), h / 2 - S(7), S(14), S(14), S(7), s:IsHovered() and C.ivory or C.bronzeL, C.ink)
		UI.Text(math.Round(v * 100) .. "%", "Praetor.Tiny", w, h / 2, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end
	return b
end

-- kills against deaths as a ring, and the ping of the last minute as a line
local function drawRing(cx, cy, r, t, frac, col)
	local n = 40
	draw.NoTexture()
	for i = 0, n - 1 do
		local a1, a2 = math.rad(i / n * 360 - 90), math.rad((i + 1) / n * 360 - 89)
		local c = (i + 0.5) / n <= frac and col or C.crimson
		surface.SetDrawColor(c.r, c.g, c.b, (i + 0.5) / n <= frac and 255 or 120)
		local c1, s1, c2, s2 = math.cos(a1), math.sin(a1), math.cos(a2), math.sin(a2)
		surface.DrawPoly({ { x = cx + c1 * r, y = cy + s1 * r }, { x = cx + c2 * r, y = cy + s2 * r }, { x = cx + c2 * (r - t), y = cy + s2 * (r - t) }, { x = cx + c1 * (r - t), y = cy + s1 * (r - t) } })
	end
end

local function drawPing(ply, x, y, w, h)
	UI.Round(x, y, w, h, S(10), C.panel2, C.line)
	local v, loss = ply:Ping(), ply:GetNW2Int("pr_loss", 0)
	UI.Text(P.Upper(P.L("sb_latency")), "Praetor.Tiny", x + S(10), y + S(6), C.muted)
	if ply:IsBot() then UI.Text("BOT", "Praetor.Tiny", x + w - S(10), y + S(6), C.dim, TEXT_ALIGN_RIGHT) return end
	local txt = v .. " ms" .. (loss > 0 and ("  ·  " .. P.L("sb_loss", { V = loss })) or "")
	UI.Text(txt, "Praetor.Tiny", x + w - S(10), y + S(6), loss > 3 and C.crimsonL or pingCol(v), TEXT_ALIGN_RIGHT)
	local hist = SB.Pings[ply:UserID()] or {}
	if #hist < 2 then return end
	local top = 60
	for _, p in ipairs(hist) do top = math.max(top, p) end
	local gx, gy, gw, gh = x + S(10), y + S(22), w - S(20), h - S(30)
	local c = pingCol(v)
	local function pt(i) return gx + gw * (i - 1) / (#hist - 1), gy + gh - gh * hist[i] / top end
	draw.NoTexture()
	for i = 1, #hist - 1 do
		local x1, y1 = pt(i)
		local x2, y2 = pt(i + 1)
		surface.SetDrawColor(c.r, c.g, c.b, 40)
		surface.DrawPoly({ { x = x1, y = y1 }, { x = x2, y = y2 }, { x = x2, y = gy + gh }, { x = x1, y = gy + gh } })
		surface.SetDrawColor(c)
		surface.DrawPoly({ { x = x1, y = y1 - 1 }, { x = x2, y = y2 - 1 }, { x = x2, y = y2 + 1 }, { x = x1, y = y1 + 1 } })
	end
end

local function buildCard(card, ply)
	card:Clear()
	card.Think = nil
	if not IsValid(ply) then
		card.Paint = function(_, w, h)
			UI.Tablet(0, 0, w, h, Color(C.panel.r, C.panel.g, C.panel.b, 215), C.line)
			UI.Text(P.L("sb_pick"), "Praetor.Small", w / 2, h / 2, C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		return
	end
	-- the open model has a line at the top of the card, with the button that closes it
	local top = card.HeadH or 0
	card.Paint = function(_, w, h)
		if not OPEN then UI.Tablet(0, 0, w, h, Color(C.panel.r, C.panel.g, C.panel.b, 215), C.line) return end
		UI.Round(0, 0, w - S(4), h - S(4), S(14), glass(236), edge(52), 1)
		UI.Text(UI.Fit(P.Upper(P.L("sb_selected")), "Praetor.Tiny", w - S(70)), "Praetor.Tiny", S(14), S(6) + top / 2, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	if card.OnX then
		local x = vgui.Create("DButton", card)
		x:SetText("")
		x:SetSize(S(26), S(26))
		x:SetPos(card:GetWide() - S(4) - S(8) - S(26), S(6) + math.floor((top - S(26)) / 2))
		x.Paint = function(b, w, h)
			b.hov = UI.Lerp(b.hov or 0, b:IsHovered() and 1 or 0, 14)
			if b.hov > 0.02 then UI.Round(0, 0, w, h, S(8), Color(C.crimson.r, C.crimson.g, C.crimson.b, 190 * b.hov)) end
			UI.Icon("cross", (w - 16) / 2, (h - 16) / 2, 16, Color(255, 255, 255, 170 + 85 * b.hov))
		end
		x.DoClick = function() UI.Sound("click") card.OnX() end
	end
	-- a new player in the card: it pops in
	card:SetAlpha(0)
	card:AlphaTo(255, 0.16)

	local isMe = ply == LocalPlayer()
	local cw, ch = card:GetWide() - S(4), card:GetTall() - S(4)
	local pad = S(12)
	local iw = cw - pad * 2

	-- model with a soft floor; flag and time of the visit on it, and the pin
	local mdlH = math.Clamp(math.floor(ch * (OPEN and 0.24 or 0.26)), S(OPEN and 100 or 130), S(210))
	local stage = vgui.Create("DPanel", card)
	stage:SetPos(pad, pad + top)
	stage:SetSize(iw, mdlH)
	stage.Paint = function(_, w, h)
		-- a little comic stage: dark backdrop, halftone dots and a spotlight on the floor
		local tint = SB.Mode() == "darkrp" and IsValid(ply) and team.GetColor(ply:Team()) or C.bronze
		UI.Round(0, 0, w, h, S(12), C.bg, C.line)
		local step = S(12)
		for gy = S(10), h - S(10), step do
			for gx = S(10) + ((gy / step) % 2) * step / 2, w - S(10), step do
				local k = 1 - math.min(1, math.abs(gx - w / 2) / (w * 0.6))
				local r = math.max(1, math.floor(S(2) * k))
				surface.SetDrawColor(tint.r, tint.g, tint.b, 22 * k)
				surface.DrawRect(gx - r / 2, gy - r / 2, r, r)
			end
		end
		for i = 0, 6 do
			local rw = w * (0.62 - i * 0.07)
			UI.Round(w / 2 - rw / 2, h - S(34) + i * 2, rw, S(16), S(8), Color(tint.r, tint.g, tint.b, 12))
		end
	end
	local mdl = vgui.Create("DModelPanel", stage)
	mdl:Dock(FILL)
	mdl:DockMargin(0, S(4), 0, S(4))
	mdl:SetModel(ply:GetModel())
	mdl:SetMouseInputEnabled(false)
	mdl:SetAmbientLight(Color(70, 74, 90))
	mdl:SetDirectionalLight(BOX_TOP, Color(255, 250, 240))
	mdl:SetDirectionalLight(BOX_FRONT, Color(150, 160, 190))
	local ent = mdl.Entity
	if IsValid(ent) then
		ent:SetSkin(ply:GetSkin())
		for _, bg in ipairs(ply:GetBodyGroups() or {}) do ent:SetBodygroup(bg.id, ply:GetBodygroup(bg.id)) end
		local pc = ply:GetPlayerColor()
		ent.GetPlayerColor = function() return pc end
		local seq = ent:LookupSequence("idle_all_01")
		if seq and seq > 0 then ent:ResetSequence(seq) end
	end
	mdl.PerformLayout = function(s) frameModel(s) end
	local yaw = 20
	mdl.LayoutEntity = function(s, e)
		yaw = yaw + FrameTime() * 22
		e:SetAngles(Angle(0, yaw, 0))
		s:RunAnimation()
	end
	local over = vgui.Create("DPanel", stage)
	over:SetPos(0, 0)
	over:SetSize(iw, mdlH)
	over:SetMouseInputEnabled(false)
	over.Paint = function(_, w, h)
		if not IsValid(ply) then return end
		local _, code = SB.Flag(ply)
		if code then
			UI.Round(S(8), S(8), 16 + S(40), S(22), S(11), Color(C.ink.r, C.ink.g, C.ink.b, 170))
			drawFlag(ply, S(17), S(19))
			UI.Text(code, "Praetor.Tiny", S(17) + 16 + S(6), S(19), C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end
	if not isMe and not ply:IsBot() then
		local pin = vgui.Create("DButton", stage)
		pin:SetText("")
		pin:SetSize(S(30), S(30))
		pin:SetPos(iw - S(38), S(8))
		pin:SetTooltip(P.L("sb_pin_d"))
		pin.Paint = function(s, w, h)
			local on = SB.Pinned(ply)
			UI.Round(0, 0, w, h, w / 2, on and C.amber or (s:IsHovered() and C.hover or C.panel2), on and C.ink or C.line)
			UI.Icon("pin", (w - 18) / 2, (h - 18) / 2, 18, on and color_white or Color(255, 255, 255, 170))
		end
		pin.DoClick = function() SB.TogglePin(ply) UI.Sound("click") SB.dirty = true end
	end

	-- name, badges, title, SteamID
	-- each line is placed from the real height of the line above, so a long or
	-- non-Latin name never touches the rank and the SteamID has its own line
	local y = pad + top + mdlH + S(8)
	local nameH = math.max(UI.FontH("Praetor.H2"), UI.NameH(ply:Nick(), "Praetor.H2"))
	local badgeY = nameH + S(5)
	local lineY = badgeY + S(22) + S(6)
	local lineH = math.max(UI.FontH("Praetor.Small"), UI.FontH("Praetor.Mono"))
	local headH = lineY + lineH + S(4)
	local head = vgui.Create("DPanel", card)
	head:SetPos(pad, y)
	head:SetSize(iw, headH)
	head.Paint = function(_, w, h)
		if not IsValid(ply) then return end
		UI.Name(ply:Nick(), "Praetor.H2", 0, 0, C.ivory, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, w)
		local style, icon = UI.PlayerRankStyle(ply)
		local x = UI.Badge(style, icon, "Praetor.Tag", 0, badgeY, S(22)) + S(6)
		local tag = ply:GetPraetorTag()
		if tag and x + UI.BadgeWidth(tag, tag.icon, "Praetor.Tag", S(22)) <= w then UI.Badge(tag, tag.icon, "Praetor.Tag", x, badgeY, S(22)) end
		local title = ply:GetPraetorTitle()
		local sid = ply:IsBot() and "BOT" or ply:SteamID()
		local cy = lineY + lineH / 2
		if title then
			surface.SetFont("Praetor.Tiny")
			local sw = surface.GetTextSize(sid)
			if UI.StyleWidth(title, "Praetor.Small") <= w - sw - S(14) then
				UI.DrawStyle(title, "Praetor.Small", 0, cy, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			UI.Text(sid, "Praetor.Tiny", w, cy, C.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		else
			UI.Text(sid, "Praetor.Mono", 0, cy, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end
	y = y + headH + S(2)

	-- Profile | Actions (only who has actions sees the second page)
	local acts = P.QuickActions and P.QuickActions(ply) or {}
	local pages = #acts > 0 and { "profile", "actions" } or { "profile" }
	local body = vgui.Create("DPanel", card)
	body.Paint = nil
	if #pages > 1 then
		local seg = vgui.Create("DPanel", card)
		seg:SetPos(pad, y)
		seg:SetSize(iw, S(32))
		local half = math.floor(iw / 2)
		seg.Paint = function(s, w, h)
			UI.Round(0, 0, w, h, h / 2, C.bg, C.line)
			-- the pill slides to the open page
			s.at = UI.Lerp(s.at or (SB.page == "actions" and 1 or 0), SB.page == "actions" and 1 or 0, 16)
			UI.Round(S(3) + math.Round(half * s.at), S(3), half - S(6), S(26), S(13), C.bronze, C.ink)
		end
		for i, id in ipairs(pages) do
			local b = vgui.Create("DButton", seg)
			b:SetText("")
			b:SetPos((i - 1) * math.floor(iw / 2) + S(3), S(3))
			b:SetSize(math.floor(iw / 2) - S(6), S(26))
			b.Paint = function(s, w, h)
				local on = SB.page == id
				s.hov = UI.Lerp(s.hov or 0, s:IsHovered() and not on and 1 or 0, 14)
				if s.hov > 0.02 then UI.Round(0, 0, w, h, h / 2, Color(C.panel3.r, C.panel3.g, C.panel3.b, 255 * s.hov)) end
				local label = P.L("sb_page_" .. id)
				surface.SetFont("Praetor.SmallB")
				local tw = surface.GetTextSize(label)
				local x = math.floor((w - tw - 22) / 2)
				UI.Icon(id == "profile" and "user" or "bolt", x, (h - 16) / 2, 16)
				UI.Text(label, "Praetor.SmallB", x + 22, h / 2, on and color_white or C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			b.DoClick = function() if SB.page ~= id then SB.page = id UI.Sound("tab") body:Build() end end
		end
		y = y + S(32) + S(10)
	end
	body:SetPos(pad, y)
	body:SetSize(iw, ch - y - pad)

	function body:Build()
		self:Clear()
		card.Think = nil
		self:SetAlpha(0)
		self:AlphaTo(255, 0.14)
		local bh = self:GetTall()
		if SB.page == "actions" and #pages > 1 then
			local ap = P.ActionPages(self, ply)
			ap:SetPos(0, 0)
			ap:SetSize(iw, bh)
			-- god, freeze, mute... change the buttons as soon as the state changes
			local state = P.QuickState(ply)
			card.Think = function()
				if not IsValid(ply) then return end
				local now = P.QuickState(ply)
				if now ~= state then state = now ap:Fill() end
			end
			return
		end

		-- the blocks of the profile, most important first: each one only enters while
		-- it fits whole, so nothing is ever cut at the bottom
		local by, gap = 0, S(8)
		local function block(h, build)
			if by + h > bh then return end
			local pnl = vgui.Create("DPanel", self)
			pnl:SetPos(0, by)
			pnl:SetSize(iw, h)
			pnl.Paint = nil
			build(pnl)
			by = by + h + gap
		end

		local TH = S(42)
		block(TH * 2 + S(6), function(p)
			p.Paint = function(_, w)
				if not IsValid(ply) then return end
				local tw = math.floor((w - S(6)) / 2)
				for i, t in ipairs(cardTiles(ply)) do
					local tx, ty = ((i - 1) % 2) * (tw + S(6)), math.floor((i - 1) / 2) * (TH + S(6))
					UI.Round(tx, ty, tw, TH, S(10), C.panel2, C.line)
					UI.Text(UI.Fit(P.Upper((t[1]:gsub(":$", ""))), "Praetor.Tiny", tw - S(20)), "Praetor.Tiny", tx + S(10), ty + S(6), C.dim)
					UI.Text(UI.Fit(tostring(t[2]), "Praetor.BodyB", tw - S(20)), "Praetor.BodyB", tx + S(10), ty + S(19), t[3] or C.ivory)
				end
			end
		end)
		block(S(62), function(p)
			p.Paint = function(_, w, h)
				if not IsValid(ply) then return end
				local x = 0
				if SB.Mode() ~= "darkrp" then
					UI.Round(0, 0, h, h, S(10), C.panel2, C.line)
					local k, d = math.max(0, ply:Frags()), ply:Deaths()
					drawRing(h / 2, h / 2, h / 2 - S(7), S(5), (k + d) > 0 and k / (k + d) or 0.5, C.laurel)
					UI.Text(string.format(k >= d * 100 and "%d" or "%.1f", d > 0 and k / d or k), "Praetor.SmallB", h / 2, h / 2 - S(5), C.ivory, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					UI.Text("K/D", "Praetor.Tiny", h / 2, h / 2 + S(8), C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					x = h + S(6)
				end
				drawPing(ply, x, 0, w - x, h)
			end
		end)
		if canSeeDetails(ply) then
			block(S(36), function(p)
				p.Paint = function(_, w)
					if not IsValid(ply) then return end
					local hp, ar = ply:Health(), ply:Armor()
					for i, v in ipairs({ { "heart", hp / math.max(1, ply:GetMaxHealth()), hp .. " HP", C.crimsonL }, { "vest", ar / math.max(1, ply.GetMaxArmor and ply:GetMaxArmor() or 100), ar .. " AR", C.sky } }) do
						local cy = (i - 1) * S(19) + S(8)
						UI.Icon(v[1], 0, cy - 8, 16)
						bar(S(22), cy - S(5), w - S(22) - S(58), S(10), v[2], v[4])
						UI.Text(v[3], "Praetor.Tiny", w, cy, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					end
				end
			end)
		end
		if #cardChips(ply) > 0 then
			block(S(22), function(p)
				p.Paint = function(_, w, h)
					if not IsValid(ply) then return end
					local x = 0
					for _, c in ipairs(cardChips(ply)) do
						surface.SetFont("Praetor.Tiny")
						local ic = c[3] and 16 + S(3) or 0
						local tw = surface.GetTextSize(c[1]) + S(14) + ic
						if x + tw > w then break end
						UI.Round(x, 0, tw, h, h / 2, c[2], C.ink)
						if c[3] then UI.Icon(c[3], x + S(6), (h - 16) / 2, 16) end
						UI.Text(c[1], "Praetor.Tiny", x + ic + (tw - ic) / 2, h / 2, inkOn(c[2]), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
						x = x + tw + S(4)
					end
				end
			end)
		end
		-- TTT: tag this player (friend, suspect, avoid, kill, missing), like TTT's own TAB
		if SB.Mode() == "ttt" and P.Setting("ttt_tags") ~= false and not isMe then
			block(S(30), function(p)
				local tb = vgui.Create("DButton", p)
				tb:SetText("")
				tb:Dock(FILL)
				tb.Paint = function(s, w, h)
					if not IsValid(ply) then return end
					local tg = tttTag(ply)
					UI.Round(0, 0, w, h, S(10), s:IsHovered() and C.hover or C.panel2, tg and tg.color or C.line)
					UI.Icon("tag", S(10), (h - 16) / 2, 16, tg and tg.color or nil)
					UI.Text(UI.Fit(P.L("sb_tag_title") .. ": " .. (tg and P.L(tg.key) or P.L("sb_tag_none")), "Praetor.SmallB", w - S(64)), "Praetor.SmallB", S(34), h / 2, tg and tg.color or C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					UI.Icon("chevdown", w - S(26), (h - 16) / 2, 16, Color(255, 255, 255, 140))
				end
				tb.DoClick = function()
					if not IsValid(ply) then return end
					UI.Sound("click")
					local items, cur = {}, tttTag(ply)
					for _, d in ipairs(TTT_TAGS) do
						items[#items + 1] = { (cur == d and "> " or "") .. P.L(d.key), "tag", function()
							if IsValid(ply) then ply.sb_tag = { txt = d.txt, color = d.color } end
						end }
					end
					if cur then
						items[#items + 1] = false
						items[#items + 1] = { P.L("sb_tag_clear"), "tag_no", function() if IsValid(ply) then ply.sb_tag = nil end end }
					end
					UI.Popup(items)
				end
			end)
		end
		if not ply:IsBot() then
			block(S(32), function(p)
				-- equal buttons, whatever their number
				local list = {}
				list[1] = UI.Button(p, P.L("copy_steamid"), "ghost", nil, function()
					SetClipboardText(ply:SteamID())
					P.Toast(P.L("copied"), ply:SteamID(), "ok", 3)
				end)
				list[2] = UI.Button(p, P.L("open_profile"), "ghost", nil, function() ply:ShowProfile() end)
				local bw = math.floor((iw - S(6)) / 2)
				for i, b in ipairs(list) do
					b:SetFont("Praetor.SmallB")
					b:SetPos((i - 1) * (bw + S(6)), 0)
					b:SetSize(bw, S(32))
				end
			end)
		end
		if not isMe and not ply:IsBot() then
			block(S(30), function(p)
				-- voice volume, and buttons to silence the voice and to hide the chat
				local sl = slider(p, "mic", function() return IsValid(ply) and not ply:IsMuted() and SB.Volume(ply) or 0 end, function(v)
					if not IsValid(ply) then return end
					if ply:IsMuted() and v > 0 then ply:SetMuted(false) end
					SB.SetVolume(ply, v)
				end)
				sl:SetTooltip(P.L("sb_volume"))
				sl:SetPos(0, 0)
				sl:SetSize(iw - S(76), S(30))
				for i, d in ipairs({ { "mic", "sb_mute_voice", function() return ply:IsMuted() end, function() ply:SetMuted(not ply:IsMuted()) end },
					{ "bubble", "sb_hide_chat", function() return SB.ChatHidden(ply) end, function() SB.ToggleChat(ply) end } }) do
					local b = vgui.Create("DButton", p)
					b:SetText("")
					b:SetTooltip(P.L(d[2]))
					b:SetPos(iw - S(70) + (i - 1) * S(36), 0)
					b:SetSize(S(34), S(30))
					b.Paint = function(s, w, h)
						if not IsValid(ply) then return end
						local off = d[3]()
						UI.Round(0, 0, w, h, S(10), off and Color(96, 30, 44) or (s:IsHovered() and C.hover or C.panel2), off and C.crimson or C.line)
						UI.Icon(d[1] .. (off and "_no" or ""), (w - 18) / 2, (h - 18) / 2, 18)
					end
					b.DoClick = function() if IsValid(ply) then d[4]() UI.Sound("toggle") end end
				end
			end)
			-- the note takes the room that is left
			block(math.Clamp(bh - by, S(34), S(64)), function(p)
				local e = UI.Entry(p, P.L("sb_note_hint"), SB.Note(ply), function(v) SB.SetNote(ply, v) end)
				e:SetMultiline(true)
				e:SetFont("Praetor.Small")
				e:Dock(FILL)
				e:SetTooltip(P.L("sb_note_d"))
				typing(e)
			end)
		end
	end
	body:Build()
end

-- ------------------------------------------------------------------ frame

-- the padlock: the board stays open after TAB is released
-- Often that happens with TAB still down: while it is the same press, the game and the text boxes
-- keep getting "TAB" again and again, and none of those may close the board (SB.held).
function SB.Keep(on)
	SB.kept = on and true or false
	SB.held = SB.kept and (input.IsKeyDown(KEY_TAB) and true or SB.held) or false
	SB.keptAt = SB.kept and RealTime() or nil
end

local FEED = { join = { "door", "sb_feed_join" }, leave = { "undo", "sb_feed_leave" }, lead = { "crown", "sb_feed_lead" } }

-- numbers of the server, from the most to the least important
local function serverTiles(list)
	local ping, n = 0, 0
	for _, p in ipairs(list) do if not p:IsBot() then ping, n = ping + p:Ping(), n + 1 end end
	ping = n > 0 and math.Round(ping / n) or 0
	local pf = GetGlobal2Int("pr_fps", 0)
	local up = GetGlobal2Float("pr_up", -1)
	local out = {
		{ "bars", "sb_st_ping", n > 0 and (ping .. " ms") or "-", pingCol(ping) },
		{ "speed", "sb_st_pfps", pf > 0 and tostring(pf) or "-", pf <= 0 and C.muted or pf >= 60 and C.laurel or pf >= 35 and C.amber or C.crimsonL },
		{ "map", "sb_st_map", fmtTime(CurTime()) },
	}
	if up >= 0 then out[#out + 1] = { "clock", "sb_st_up", fmtTime(CurTime() + up) } end
	local peak, uniq = GetGlobal2Int("pr_peak", 0), GetGlobal2Int("pr_unique", 0)
	if peak > 0 then out[#out + 1] = { "star", "sb_st_peak", peak } end
	if uniq > 0 then out[#out + 1] = { "players", "sb_st_unique", uniq } end
	return out
end

function SB.Open()
	if IsValid(SB.frame) then
		-- TAB again while it is kept open: close it
		if SB.kept then if newTab() then SB.Close() end return end
		SB.frame:Remove()
	end
	SB.Keep(false)
	SB.query = ""
	SB.UpdatePodium()
	OPEN = SB.Style() == "open"
	local OFF = OPEN and 0 or S(6)
	local w = math.min(ScrW() - S(40), S(1260))
	local h = math.min(ScrH() - S(90), S(850))
	local boxW = w
	if OPEN then w, h, boxW = ScrW(), ScrH(), math.min(math.floor(ScrW() * 0.8), S(1460)) end
	local cardW = math.Clamp(math.floor(boxW * 0.28), S(290), S(344))
	local ev = UI.Event("scoreboard")
	-- an EditablePanel: text boxes only get the keyboard inside one
	local f = vgui.Create("EditablePanel")
	SB.frame = f
	f:SetSize(w, h)
	f:SetPos(math.floor((ScrW() - w) / 2), math.floor((ScrH() - h) / 2) + (ev and not OPEN and S(14) or 0))
	f:MakePopup()
	f:SetKeyboardInputEnabled(false)
	if OPEN then f:SetAlpha(0) f:AlphaTo(255, 0.16) else UI.PopIn(f, 0.3) end
	SB.cols = columns()

	-- ---------------------------------------------------------------- measures
	local pw, ph = w - OFF, h - OFF
	local pad = S(16)
	local HEAD = S(76)
	local FOOT = S(34)
	local notice = P.Trim(tostring(P.Setting("scoreboard_notice") or ""))
	local top = HEAD + S(12)
	if OPEN then
		-- no window: the same parts, in a column in the middle of the screen
		pad = math.floor((ScrW() - boxW) / 2)
		HEAD = math.max(S(28), math.floor(ScrH() * 0.06)) + S(76)
		FOOT = S(72)
		top = HEAD + S(50)
	end
	local noticeY = top
	if notice ~= "" then top = top + S(30) + S(8) end
	local listX, listW = pad, pw - cardW - pad * 2 - S(12)
	if OPEN then listW = boxW + S(3) end
	local stats = P.Setting("scoreboard_stats") ~= false
	local showStats = stats
	if OPEN then stats = false end -- there they are in the line under the title
	local statsY = top
	local y = top
	if stats then y = y + S(46) + S(10) end
	local toolsY = y
	y = y + S(32) + S(8)
	local colsY = y
	y = y + S(22) + S(2)
	local listH = ph - FOOT - y

	local thumb = P.MapThumb and P.MapThumb(game.GetMap())
	local sky, deco = {}, {}
	-- what the header counts, in both models: { icon, text, colour }
	local function counters(all, mode)
		local staff, police, wanted = 0, 0, 0
		for _, p in ipairs(all) do
			if P.IsStaff(p) then staff = staff + 1 end
			if mode == "darkrp" then
				if isCP(p) then police = police + 1 end
				if rp(p, "wanted") then wanted = wanted + 1 end
			end
		end
		local chips = { { "shield", staff .. " " .. P.L("sb_staff_on") } }
		if mode == "darkrp" then
			chips[#chips + 1] = { "police", police .. " " .. P.L("sb_police_on") }
			if wanted > 0 then chips[#chips + 1] = { "wanted", wanted .. " " .. P.L("sb_wanted_on"), C.crimson } end
		elseif mode == "ttt" then
			local tc = tttClock()
			if tc then chips[#chips + 1] = { "clock", tc } end
			local left = GetGlobalInt("ttt_rounds_left", -1)
			if left >= 0 then chips[#chips + 1] = { "bolt", P.L("sb_rounds_left", { V = left }) } end
		end
		if ev then chips[#chips + 1] = { UI.EventInfo[ev].icon, P.L("ev_" .. ev), UI.EventInfo[ev].col } end
		return chips
	end
	local function drawNotice(x, w2)
		UI.Round(x, noticeY, w2, S(30), S(10), Color(70, 52, 16, 235), C.amber)
		UI.Icon("megaphone", x + S(10), noticeY + (S(30) - 18) / 2, 18)
		UI.Text(UI.Fit(notice, "Praetor.SmallB", w2 - S(50)), "Praetor.SmallB", x + S(38), noticeY + S(15), C.ivory, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	-- the last things that happened, from x up to `limit`; returns how many fit
	local function drawFeed(x, fy, limit, max)
		local shown = 0
		for _, e in ipairs(SB.Feed) do
			local info = FEED[e.kind]
			local ago = math.floor(RealTime() - e.t)
			if info and ago < 600 then
				local txt = P.L(info[2], { S = UI.Fit(UI.PlainName(e.name), "Praetor.Small", S(150)) })
				local when = ago < 60 and ago .. "s" or math.floor(ago / 60) .. "m"
				surface.SetFont("Praetor.Small")
				local tw = surface.GetTextSize(txt)
				surface.SetFont("Praetor.Tiny")
				local aw = surface.GetTextSize(when)
				local total = 16 + S(6) + tw + S(6) + aw
				if x + total > limit or shown >= max then break end
				local a = shown == 0 and 255 or 150
				UI.Icon(info[1], x, fy - 8, 16, Color(255, 255, 255, a))
				UI.Text(txt, "Praetor.Small", x + 16 + S(6), fy, Color(C.text.r, C.text.g, C.text.b, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				UI.Text(when, "Praetor.Tiny", x + 16 + S(6) + tw + S(6), fy, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				x = x + total + S(18)
				shown = shown + 1
			end
		end
		return shown
	end

	-- the picture of the map: it fills its whole frame, with round corners and a thin light edge
	local function drawThumb(x, y, size)
		if not thumb and P.MapThumb then thumb = P.MapThumb(game.GetMap()) end
		local rad, o = math.floor(size * 0.2), UI.BW()
		UI.Round(x - o, y - o + S(2), size + o * 2, size + o * 2, rad + o, C.ink)
		UI.Round(x - o, y - o, size + o * 2, size + o * 2, rad + o, C.ink)
		if thumb then
			UI.RoundPic(thumb, x, y, size, size, rad)
		else
			UI.Round(x, y, size, size, rad, C.panel3)
			UI.Icon("map", x + (size - 32) / 2, y + (size - 32) / 2, 32)
		end
		UI.Ring(x, y, size, size, rad, o, Color(C.edge.r, C.edge.g, C.edge.b, 235))
	end

	local function paintOpen()
		local mode, all = SB.Mode(), everyone()
		UI.Backdrop(pw, ph, 5)
		if ev then UI.EventScene(sky, ev, pw, ph, pad) end
		local x1, x2 = pad, pad + boxW
		local hy, hh = HEAD - S(76), S(76)

		-- left: picture of the map, a thin line, the title and the line under it
		drawThumb(x1, hy, hh)
		if ev then UI.EventPic(ev, x1, hy, hh) end
		UI.Rect(x1 + hh + S(20), hy + S(4), 1, hh - S(8), edge(90))
		local tx = x1 + hh + S(40)

		-- right: how many are here, and before it staff, police, the clock of the round...
		local count = string.format("%02d / %02d", #all, game.MaxPlayers())
		local label = P.Upper(P.L("sb_connected"))
		surface.SetFont("Praetor.Hero")
		local cw2 = surface.GetTextSize(count)
		surface.SetFont("Praetor.Tiny")
		local blockW = math.max(cw2, (surface.GetTextSize(label)))
		UI.Text(count, "Praetor.Hero", x2, hy + S(28), color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		UI.Text(label, "Praetor.Tiny", x2, hy + S(62), C.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		local title = P.Upper(P.L("sb_players"))
		surface.SetFont("Praetor.Giant")
		local titleW = surface.GetTextSize(title)
		local x = x2 - blockW - S(26)
		local cy = hy + S(12)
		for _, c in ipairs(counters(all, mode)) do
			surface.SetFont("Praetor.SmallB")
			local tw = surface.GetTextSize(c[2]) + S(10) + 20 + S(6) + S(13)
			if x - tw < tx + titleW + S(24) then break end
			x = x - tw
			local col = c[3]
			UI.Round(x, cy, tw, S(32), S(16), col and Color(col.r, col.g, col.b, 150) or glass(150), col and Color(col.r, col.g, col.b) or edge(40), 1)
			UI.Icon(c[1], x + S(10), cy + (S(32) - 20) / 2, 20)
			UI.Text(c[2], "Praetor.SmallB", x + S(10) + 20 + S(6), cy + S(16), col and color_white or C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			x = x - S(8)
		end
		-- Halloween: the moon goes in the middle of what is empty between the title and the counters
		local from = tx + titleW + S(20)
		sky.moon = x - from > S(190) and { (from + x) / 2, hy + S(22), S(112) } or nil
		draw.SimpleText(title, "Praetor.Giant", tx + S(3), hy + S(28) + S(4), C.bronze, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(title, "Praetor.Giant", tx, hy + S(28), color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local sub = P.Trim(tostring(P.Setting("scoreboard_title") or ""))
		if sub == "" then sub = mode == "darkrp" and "DarkRP" or mode == "ttt" and "Trouble in Terrorist Town" or (GAMEMODE and GAMEMODE.Name) or engine.ActiveGamemode() end
		UI.Text(UI.Fit(P.Upper(sub), "Praetor.SmallB", math.max(S(80), x - tx)), "Praetor.SmallB", tx, hy + S(64), C.bronzeL, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		-- under it: the server on the left; the map and the numbers of the server on the right
		local ly = HEAD + S(26)
		local right = x2
		right = right - UI.Text(game.GetMap(), "Praetor.Small", right, ly, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER) - S(20)
		if showStats then
			for _, t in ipairs(serverTiles(all)) do
				local lab, val = P.Upper(P.L(t[2])), tostring(t[3])
				surface.SetFont("Praetor.SmallB")
				local vw = surface.GetTextSize(val)
				surface.SetFont("Praetor.Tiny")
				local lw = surface.GetTextSize(lab)
				local total = 16 + S(6) + lw + S(6) + vw
				if right - total < x1 + boxW * 0.4 then break end
				local at = right - total
				UI.Icon(t[1], at, ly - 8, 16, Color(255, 255, 255, 200))
				UI.Text(lab, "Praetor.Tiny", at + 16 + S(6), ly, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				UI.Text(val, "Praetor.SmallB", right, ly, t[4] or C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				right = at - S(18)
			end
		end
		UI.Text(UI.Fit(GetHostName(), "Praetor.BodyB", right - x1 - S(10)), "Praetor.BodyB", x1, ly, C.ivory, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if notice ~= "" then drawNotice(x1, boxW) end

		-- bottom of the screen: what happened, what to do, and how to close
		local fy = ph - S(36)
		local hint = P.L(#all == 1 and "sb_on_one" or "sb_on_many", { V = #all }) .. "  ·  " .. P.L(f.cardOpen and "sb_do_close" or "sb_do_pick")
		surface.SetFont("Praetor.Body")
		local hw = surface.GetTextSize(hint)
		UI.Text(hint, "Praetor.Body", pw / 2, fy, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		drawFeed(f.linksX or S(28), fy, pw / 2 - hw / 2 - S(24), 2)
		local key = SB.kept and "ESC" or "TAB"
		local kt = P.L(SB.kept and (f.cardOpen and "sb_key_card" or "sb_key_close") or "sb_key_release")
		local kx = f.keyX or pw - S(28)
		kx = kx - UI.Text(kt, "Praetor.Body", kx, fy, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER) - S(12)
		surface.SetFont("Praetor.SmallB")
		local kw = surface.GetTextSize(key) + S(22)
		UI.Round(kx - kw, fy - S(15), kw, S(30), S(8), glass(150), edge(190), 1)
		UI.Text(key, "Praetor.SmallB", kx - kw / 2, fy, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	f.Paint = function()
		if OPEN then paintOpen() return end
		local mode = SB.Mode()
		UI.Window(0, 0, pw, ph, Color(C.bg.r, C.bg.g, C.bg.b, 246))
		local bw = UI.BW()
		if ev then UI.EventSky(sky, ev, bw * 2, bw * 2, pw - bw * 4, ph - bw * 4, ev == "halloween" and 6 or 40, 0.7) end
		draw.RoundedBoxEx(S(14), bw, bw, pw - bw * 2, HEAD - bw, Color(C.panel.r, C.panel.g, C.panel.b, 235), true, true, false, false)
		UI.Rect(bw, HEAD, pw - bw * 2, bw, C.line)

		-- left: picture of the map, server name, gamemode and map
		local tx, ts = S(20), S(52)
		local ty = math.floor((HEAD - ts) / 2)
		drawThumb(tx, ty, ts)

		-- right: counters (the padlock has its own place at the end)
		local all = everyone()
		local chips = counters(all, mode)
		table.insert(chips, 1, { "players", #all .. " / " .. game.MaxPlayers() })
		-- the chips that fit next to a name of at least S(200); the name gets the rest
		local right = pw - pad - S(38) - S(10)
		local nameX = tx + ts + S(14)
		surface.SetFont("Praetor.SmallB")
		local x = right
		local cy = math.floor((HEAD - S(32)) / 2)
		for i, c in ipairs(chips) do
			surface.SetFont("Praetor.SmallB")
			local tw = surface.GetTextSize(c[2]) + S(46)
			if x - tw < nameX + S(200) then break end
			x = x - tw
			UI.Comic(x, cy, tw, S(32), S(16), c[3] or C.panel2, c[3] and C.ink or C.line, S(3))
			UI.Icon(c[1], x + S(10), cy + (S(32) - 20) / 2, 20)
			UI.Text(c[2], "Praetor.SmallB", x + S(36), cy + S(16), c[3] and color_white or C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			x = x - S(8)
		end
		local leftW = x - nameX - S(12)
		local name = UI.Fit(GetHostName(), "Praetor.H1", leftW)
		local nh = UI.FontH("Praetor.H1")
		local ny = math.floor((HEAD - nh - S(22)) / 2)
		draw.SimpleText(name, "Praetor.H1", nameX + S(2), ny + S(3), C.bronzeD)
		draw.SimpleText(name, "Praetor.H1", nameX, ny, C.ivory)
		local sub = P.Setting("scoreboard_title")
		if not sub or sub == "" then sub = game.GetMap() end
		local sx, sy = nameX, ny + nh + S(12)
		if mode ~= "standard" then
			local tag = mode == "darkrp" and "DarkRP" or "TTT"
			surface.SetFont("Praetor.Tiny")
			local tw = surface.GetTextSize(tag) + S(16)
			UI.Round(sx, sy - S(9), tw, S(18), S(9), C.bronze, C.ink)
			UI.Text(tag, "Praetor.Tiny", sx + tw / 2, sy, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			sx = sx + tw + S(8)
		end
		UI.Text(UI.Fit(sub, "Praetor.Small", math.max(S(40), leftW - (sx - nameX))), "Praetor.Small", sx, sy, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		if notice ~= "" then drawNotice(pad, pw - pad * 2) end

		if stats then
			local tiles = serverTiles(all)
			local gap = S(8)
			local n = math.max(1, math.min(#tiles, math.floor((listW + gap) / (S(112) + gap))))
			local tw = (listW - gap * (n - 1)) / n
			for i = 1, n do
				local t = tiles[i]
				local x0 = math.floor(listX + (i - 1) * (tw + gap))
				local w0 = math.floor(listX + (i - 1) * (tw + gap) + tw) - x0
				UI.Round(x0, statsY, w0, S(46), S(10), Color(C.panel2.r, C.panel2.g, C.panel2.b, 225), C.line)
				UI.Icon(t[1], x0 + S(10), statsY + (S(46) - 22) / 2, 22)
				local lx = x0 + S(10) + 22 + S(8)
				UI.Text(UI.Fit(P.Upper(P.L(t[2])), "Praetor.Tiny", x0 + w0 - lx - S(6)), "Praetor.Tiny", lx, statsY + S(8), C.muted)
				UI.Text(UI.Fit(tostring(t[3]), "Praetor.BodyB", x0 + w0 - lx - S(6)), "Praetor.BodyB", lx, statsY + S(21), t[4] or C.ivory)
			end
		end

		-- bottom: the last things that happened
		local fy = ph - FOOT / 2
		local shown = drawFeed(pad, fy, (f.linksX or pw) - S(20), 99)
		if shown == 0 then
			UI.Text(UI.Fit(P.L("sb_hint"), "Praetor.Small", (f.linksX or pw) - pad - S(20)), "Praetor.Small", pad, fy, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		-- lights, flags... standing on the top edge
		if ev then
			local old = DisableClipping(true)
			-- a hat goes over the edge of the window: the string starts after it
			local x0 = UI.EventHasHat(ev) and S(92) or S(16)
			UI.EventString(deco, ev, x0, 0, pw - x0 - S(16), 1)
			UI.EventPic(ev, tx, ty, ts)
			DisableClipping(old)
		end
	end

	-- ---------------------------------------------------------------- padlock
	local lock = vgui.Create("DButton", f)
	lock:SetText("")
	lock:SetSize(S(38), S(38))
	lock:SetPos(pw - pad - S(38), math.floor((HEAD - S(38)) / 2))
	if OPEN then
		lock:SetPos(pw - S(28) - S(36), ph - S(36) - S(19))
		f.keyX = pw - S(28) - S(36) - S(16)
	end
	lock:SetTooltip(P.L("sb_keep_d"))
	lock.Paint = function(s, lw, lh)
		s.hov = UI.Lerp(s.hov or 0, s:IsHovered() and 1 or 0, 14)
		local on = SB.kept
		if OPEN then
			UI.Round(0, 0, lw - S(2), lh, S(10), on and C.bronze or glass(150 + 60 * s.hov), on and C.bronzeL or edge(50 + 90 * s.hov), 1)
			UI.Icon(on and "lock" or "lock_ok", (lw - S(2) - 20) / 2, (lh - 20) / 2, 20)
			return
		end
		UI.Round(S(2), S(3), lw - S(2), lh - S(3), S(12), C.ink)
		UI.Round(0, 0, lw - S(2), lh - S(3), S(12), on and C.bronze or P.LerpColor(s.hov, C.panel2, C.hover), on and C.ink or P.LerpColor(s.hov, C.line, C.lineL))
		UI.Icon(on and "lock" or "lock_ok", (lw - S(2) - 20) / 2, (lh - S(3) - 20) / 2, 20)
	end
	lock.DoClick = function()
		UI.Sound("toggle")
		if SB.kept and not input.IsKeyDown(KEY_TAB) then SB.Close() return end
		SB.Keep(not SB.kept)
	end

	-- ---------------------------------------------------------------- search, filters, views
	local tools = vgui.Create("DPanel", f)
	tools:SetPos(listX, toolsY)
	tools:SetSize(listW, S(32))
	tools.Paint = nil
	local search, sEntry = UI.IconEntry(tools, P.L("sb_search"), "", "search", function(v) SB.query = v SB.dirty = true end)
	sEntry:SetFont("Praetor.Small")
	search:SetPos(0, 0)
	search:SetSize(math.Clamp(math.floor(listW * 0.28), S(160), S(240)), S(32))
	typing(sEntry)

	-- the colours of the buttons of this bar: solid in the window, glass without it
	local plain, plainHov, rim = OPEN and glass(150) or C.panel2, OPEN and Color(40, 30, 74, 210) or C.hover, OPEN and edge(40) or C.line
	local segW = S(34) * #VIEWS + S(6)
	local seg = vgui.Create("DPanel", tools)
	seg:SetPos(listW - segW, 0)
	seg:SetSize(segW, S(32))
	seg.Paint = function(s, sw, sh)
		UI.Round(0, 0, sw, sh, S(12), OPEN and plain or C.bg, rim)
		local to = 0
		for i, v in ipairs(VIEWS) do if view() == v[1] then to = i - 1 end end
		s.at = UI.Lerp(s.at or to, to, 16)
		UI.Round(S(4) + math.Round(S(34) * s.at), S(3), S(32), S(26), S(9), C.bronze, C.ink)
	end
	for i, v in ipairs(VIEWS) do
		local b = vgui.Create("DButton", seg)
		b:SetText("")
		b:SetTooltip(P.L("sb_view_" .. v[1]))
		b:SetPos(S(3) + (i - 1) * S(34), S(3))
		b:SetSize(S(34), S(26))
		b.Paint = function(s, bw, bh)
			local on = view() == v[1]
			s.hov = UI.Lerp(s.hov or 0, s:IsHovered() and not on and 1 or 0, 14)
			s.sel = UI.Lerp(s.sel or (on and 1 or 0), on and 1 or 0, 16)
			if s.hov > 0.02 then UI.Round(S(1), 0, bw - S(2), bh, S(9), Color(C.panel3.r, C.panel3.g, C.panel3.b, 255 * s.hov)) end
			UI.Icon(v[2], (bw - 16) / 2, (bh - 16) / 2, 16, Color(255, 255, 255, 150 + 105 * math.max(s.sel, s.hov * 0.6)))
		end
		b.DoClick = function() if view() ~= v[1] then UI.Sound("tab") RunConsoleCommand("praetor_tab_view", v[1]) viewVar:SetString(v[1]) SB.dirty, SB.fresh = true, true end end
	end

	-- goes from one model of the TAB to the other (only on this computer)
	local swap = vgui.Create("DButton", tools)
	swap:SetText("")
	swap:SetTooltip(P.L(OPEN and "sb_to_window" or "sb_to_open"))
	swap:SetSize(S(34), S(32))
	swap:SetPos(listW - segW - S(8) - S(34), 0)
	swap.Paint = function(b, bw, bh)
		b.hov = UI.Lerp(b.hov or 0, b:IsHovered() and 1 or 0, 14)
		UI.Round(0, 0, bw, bh, S(12), P.LerpColor(b.hov, plain, plainHov), P.LerpColor(b.hov, rim, C.lineL))
		local n, t = S(16), math.max(1, S(2))
		local ix, iy = math.floor((bw - n) / 2), math.floor((bh - n) / 2)
		local col = Color(255, 255, 255, 170 + 85 * b.hov)
		if OPEN then
			-- a small window
			UI.Outline(ix, iy, n, n, col, t)
			UI.Rect(ix, iy, n, S(5), col)
		else
			-- the four corners of the screen
			local c = S(6)
			for _, q in ipairs({ { ix, iy, 1, 1 }, { ix + n, iy, -1, 1 }, { ix, iy + n, 1, -1 }, { ix + n, iy + n, -1, -1 } }) do
				UI.Rect(q[3] > 0 and q[1] or q[1] - c, q[4] > 0 and q[2] or q[2] - t, c, t, col)
				UI.Rect(q[3] > 0 and q[1] or q[1] - t, q[4] > 0 and q[2] or q[2] - c, t, c, col)
			end
		end
	end
	swap.DoClick = function()
		UI.Sound("tab")
		local to, kept = OPEN and "window" or "open", SB.kept
		RunConsoleCommand("praetor_tab_style", to)
		styleVar:SetString(to)
		f:Remove()
		SB.frame = nil
		SB.Open()
		SB.Keep(kept)
	end

	-- one button for all the filters: it draws the chips that fit and knows which was clicked
	local chipsX = search:GetWide() + S(10)
	local chipBar = vgui.Create("DButton", tools)
	chipBar:SetText("")
	chipBar:SetPos(chipsX, 0)
	chipBar:SetSize(listW - segW - S(42) - S(10) - chipsX, S(32))
	local hits, lit = {}, {}
	chipBar.Paint = function(s, bw, bh)
		hits = {}
		local x = 0
		local mode, all = SB.Mode(), everyone()
		local mx, my = s:CursorPos()
		for _, flt in ipairs(FILTERS) do
			if not flt.mode or flt.mode == mode then
				local n = 0
				for _, p in ipairs(all) do if flt[2](p) then n = n + 1 end end
				if n > 0 or not flt.hide or SB.filter == flt[1] then
					local on = SB.filter == flt[1]
					local label, num = P.L("sb_f_" .. flt[1]), tostring(n)
					surface.SetFont("Praetor.SmallB")
					local tw = surface.GetTextSize(label)
					surface.SetFont("Praetor.Tiny")
					local nw = math.max(S(18), surface.GetTextSize(num) + S(10))
					local total = S(12) + tw + S(7) + nw + S(7)
					if x + total > bw then break end
					local hov = s:IsHovered() and mx >= x and mx < x + total
					local ch = bh - S(2)
					local l = lit[flt[1]] or { on and 1 or 0, 0 }
					lit[flt[1]] = l
					l[1], l[2] = UI.Lerp(l[1], on and 1 or 0, 14), UI.Lerp(l[2], hov and 1 or 0, 14)
					UI.Round(x, S(1), total, ch, ch / 2, P.LerpColor(l[1], P.LerpColor(l[2], plain, plainHov), C.bronze), P.LerpColor(l[1], rim, C.ink))
					UI.Text(label, "Praetor.SmallB", x + S(12), bh / 2, P.LerpColor(l[1], C.text, color_white), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					UI.Round(x + total - S(7) - nw, bh / 2 - S(9), nw, S(18), S(9), P.LerpColor(l[1], C.bg, C.ink))
					UI.Text(num, "Praetor.Tiny", x + total - S(7) - nw / 2, bh / 2, on and color_white or C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					hits[#hits + 1] = { x, x + total, flt[1] }
					x = x + total + S(6)
				end
			end
		end
	end
	chipBar.DoClick = function(s)
		local mx = s:CursorPos()
		for _, r in ipairs(hits) do
			if mx >= r[1] and mx < r[2] then
				UI.Sound("click")
				SB.filter = (SB.filter == r[3] and r[3] ~= "all") and "all" or r[3]
				SB.dirty, SB.fresh = true, true
				return
			end
		end
	end

	-- ---------------------------------------------------------------- titles of the columns (click = sort)
	local list
	local function rowW() return (IsValid(list) and list:GetCanvas():GetWide() or listW) - S(3) end
	local colHead = vgui.Create("DButton", f)
	colHead:SetText("")
	colHead:SetPos(listX, colsY)
	colHead:SetSize(listW, S(22))
	local zones = {}
	colHead.Paint = function(s, _, chh)
		zones = {}
		local L = layout(rowW())
		local mx = s:IsHovered() and s:CursorPos() or -1
		local function title(id, label, x0, x1, center)
			local on = SB.sort and SB.sort.id == id
			local hov = id and mx >= x0 and mx < x1
			local col = on and C.bronzeL or hov and C.text or C.muted
			local txt = UI.Fit(P.Upper(label), "Praetor.Tiny", x1 - x0 - (on and S(14) or S(2)))
			surface.SetFont("Praetor.Tiny")
			local tw = surface.GetTextSize(txt)
			local tx = center and math.floor((x0 + x1) / 2 - tw / 2 - (on and S(5) or 0)) or x0
			UI.Text(txt, "Praetor.Tiny", tx, chh / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if on then
				-- arrow: down = biggest first
				local ax, ay, r = tx + tw + S(7), chh / 2, S(4)
				draw.NoTexture()
				surface.SetDrawColor(col)
				if SB.sort.up then surface.DrawPoly({ { x = ax - r, y = ay + r * 0.6 }, { x = ax, y = ay - r * 0.7 }, { x = ax + r, y = ay + r * 0.6 } })
				else surface.DrawPoly({ { x = ax - r, y = ay - r * 0.6 }, { x = ax + r, y = ay - r * 0.6 }, { x = ax, y = ay + r * 0.7 } }) end
			end
			if id then zones[#zones + 1] = { x0, x1, id } end
		end
		title("name", P.L("col_name"), L.nameX, L.nameX + L.nameW)
		if L.badgeW > S(40) then title(nil, P.L("col_rank"), L.badgeX, L.badgeX + L.badgeW) end
		for i, c in ipairs(SB.cols or {}) do title(c[1], P.L(c[2]), L.cols[i], L.cols[i] + c[3], true) end
	end
	colHead.DoClick = function(s)
		local mx = s:CursorPos()
		for _, z in ipairs(zones) do
			if mx >= z[1] and mx < z[2] then
				UI.Sound("click")
				-- first click: biggest first; second: smallest first; third: back to the groups
				if not SB.sort or SB.sort.id ~= z[3] then SB.sort = { id = z[3] }
				elseif not SB.sort.up then SB.sort.up = true
				else SB.sort = nil end
				SB.dirty, SB.fresh = true, true
				return
			end
		end
	end

	list = UI.Scroll(f)
	if OPEN then list.PaintOver = nil end -- its fade is the colour of a window, and here there is none

	local card = vgui.Create("DPanel", f)
	local cardTop = OPEN and colsY + S(24) or top
	card:SetPos(pw - cardW - pad, cardTop)
	card:SetSize(cardW + S(4), ph - FOOT - cardTop)
	f.cardK = 0

	local function placeList()
		local cards = view() == "cards"
		colHead:SetVisible(not cards)
		local ly = cards and colsY or (colsY + S(24))
		-- the open model: the list gives room to the card when it comes
		local k = 1 - (1 - f.cardK) ^ 3
		local lw = listW - (OPEN and math.floor((cardW + S(18)) * k) or 0)
		colHead:SetWide(lw)
		list:SetPos(listX, ly)
		list:SetSize(lw, ph - FOOT - ly)
		if OPEN then
			card:SetPos(pad + boxW - cardW + math.floor(S(60) * (1 - k)), cardTop)
			card:SetVisible(f.cardK > 0)
			if not f.cardOpen then card:SetAlpha(255 * f.cardK) end
		end
	end

	local function closeCard()
		f.cardOpen = false
		SB.selected = nil
		card:Stop()
	end
	if OPEN then
		card.HeadH, card.OnX = S(28), closeCard
		card:SetVisible(false)
		f.OnMousePressed = function() if f.cardOpen then closeCard() end end
	end

	local function pick(ply)
		-- the same player again: the card goes away
		if OPEN and f.cardOpen and SB.selected == ply then closeCard() return end
		SB.selected = ply
		f.cardOpen = true
		card:Stop()
		buildCard(card, ply)
	end

	-- ---------------------------------------------------------------- links of the server
	local lx = OPEN and S(28) or pw - pad
	for _, l in ipairs(SB.Links()) do
		local b = vgui.Create("DButton", f)
		b:SetText("")
		surface.SetFont("Praetor.SmallB")
		local bw = surface.GetTextSize(l[1]) + S(40)
		if OPEN then
			-- at the left, up to a third of the screen
			if lx + bw > pw * 0.32 then b:Remove() break end
			b:SetPos(lx, ph - S(36) - S(14))
			b:SetSize(bw, S(28))
			lx = lx + bw + S(8)
		else
			lx = lx - bw
			b:SetPos(lx, ph - FOOT + math.floor((FOOT - S(24)) / 2))
			b:SetSize(bw, S(24))
			lx = lx - S(6)
		end
		b:SetTooltip(l[2])
		local icon = l[2]:find("discord", 1, true) and "discord" or "link"
		b.Paint = function(s, w2, h2)
			UI.Round(0, 0, w2, h2, h2 / 2, s:IsHovered() and C.bronze or plain, s:IsHovered() and C.ink or rim)
			UI.Icon(icon, S(9), (h2 - 16) / 2, 16)
			UI.Text(l[1], "Praetor.SmallB", S(30), h2 / 2, s:IsHovered() and color_white or C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		b.DoClick = function() UI.Sound("click") gui.OpenURL(l[2]) end
	end
	f.linksX = OPEN and lx > S(28) and lx + S(10) or lx

	-- ---------------------------------------------------------------- filling the list
	local signature
	local first = true
	local function groupHead(g, gi)
		local head = vgui.Create("DPanel", list)
		head:Dock(TOP)
		head:SetTall(S(30))
		head:DockMargin(0, gi == 1 and 0 or S(8), 0, S(4))
		head.Paint = function(_, hw, hh)
			local x = 0
			local ph2 = hh - S(4)
			if g.style then
				x = UI.Badge(g.style, g.icon, "Praetor.Tag", 0, (ph2 - S(22)) / 2, S(22)) + S(8)
			else
				local col = g.col or C.bronzeL
				local t = UI.Fit(P.Upper(g.title or ""), "Praetor.SmallB", hw * 0.6)
				surface.SetFont("Praetor.SmallB")
				local pw2 = surface.GetTextSize(t) + S(24) + (g.icon and S(22) or 0)
				if OPEN then UI.Round(0, 0, pw2, ph2, ph2 / 2, col) else UI.Comic(0, 0, pw2, ph2, ph2 / 2, col, C.ink, S(2)) end
				x = S(12)
				if g.icon then UI.Icon(g.icon, x - S(2), (ph2 - 16) / 2, 16) x = x + S(20) end
				UI.Text(t, "Praetor.SmallB", x, ph2 / 2, inkOn(col), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				x = pw2 + S(10)
			end
			-- count; DarkRP jobs with a limit show "2 / 4"
			local n = tostring(#g.players)
			local job = g.team and jobOf(g.team)
			if job and (tonumber(job.max) or 0) > 0 then n = n .. " / " .. job.max end
			surface.SetFont("Praetor.Tiny")
			local nw = surface.GetTextSize(n) + S(14)
			UI.Round(x, (ph2 - S(18)) / 2, nw, S(18), S(9), OPEN and glass(160) or C.panel3, OPEN and edge(40) or C.line)
			UI.Text(n, "Praetor.Tiny", x + nw / 2, ph2 / 2, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			UI.Rect(x + nw + S(8), math.floor(ph2 / 2), hw - x - nw - S(12), OPEN and 1 or 2, OPEN and edge(40) or Color(C.line.r, C.line.g, C.line.b, 150))
		end
	end

	local function rebuild(groups)
		SB.cols = columns()
		placeList()
		local keep = list:GetVBar():GetScroll()
		list:Clear()
		local n = 0
		local v = view()
		-- a full server: the list gets compact by itself
		local compact = v == "compact" or (v == "list" and #everyone() > 48)
		for gi, g in ipairs(groups) do
			groupHead(g, gi)
			local grid
			if v == "cards" then
				grid = vgui.Create("DPanel", list)
				grid:Dock(TOP)
				grid:DockMargin(0, 0, 0, S(4))
				grid.Paint = nil
				-- as many tiles as fit, all the same width, filling the whole line
				local tiles = {}
				grid.tiles = tiles
				grid.PerformLayout = function(s, gw)
					local gap = S(8)
					local cols = math.max(1, math.floor((gw + gap) / (S(TILE_W) + gap)))
					local tw = math.floor((gw - gap * (cols - 1)) / cols)
					for i, t in ipairs(tiles) do
						t:SetPos(((i - 1) % cols) * (tw + gap), math.floor((i - 1) / cols) * (S(TILE_H) + gap))
						t:SetSize(tw, S(TILE_H))
					end
					local rows = math.ceil(#tiles / cols)
					local th = rows * S(TILE_H) + (rows - 1) * gap
					if s:GetTall() ~= th then s:SetTall(th) end
				end
			end
			for _, ply in ipairs(g.players) do
				local r
				if grid then r = makeTile(grid, ply, pick) grid.tiles[#grid.tiles + 1] = r
				else r = makeRow(list, ply, pick, compact) end
				-- the rows come in one after another when the TAB opens, and faster when the
				-- player changes the view, the filter or the order (never when someone joins)
				n = n + 1
				if (first or SB.fresh) and n <= 18 then
					r:SetAlpha(0)
					r:AlphaTo(255, first and 0.16 or 0.12, n * (first and 0.02 or 0.008))
				end
			end
		end
		if n == 0 then
			local e = vgui.Create("DPanel", list)
			e:Dock(TOP)
			e:SetTall(S(160))
			e.Paint = function(_, ew, eh)
				UI.Icon("search", ew / 2 - 24, eh / 2 - S(44), 48, Color(255, 255, 255, 120))
				UI.Text(UI.Fit(P.L("sb_nobody"), "Praetor.BodyB", ew - S(40)), "Praetor.BodyB", ew / 2, eh / 2 + S(24), C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
		if not first and not SB.fresh then list:GetVBar():SetScroll(keep) end
		first, SB.fresh = false, nil
	end

	-- the list is rebuilt when someone joins, leaves, or the order or the groups change
	local function sig(groups)
		local t = { view(), SB.Mode() }
		for _, g in ipairs(groups) do
			t[#t + 1] = g.key
			for _, p in ipairs(g.players) do t[#t + 1] = p:EntIndex() .. p:GetUserGroup() end
		end
		return table.concat(t, ",")
	end

	local nextCheck = 0
	f.Think = function()
		if SB.held and not input.IsKeyDown(KEY_TAB) then SB.held = false end
		-- ESC closes it when it is kept open (and not the game's menu behind)
		if SB.kept and gui.IsGameUIVisible() then
			gui.HideGameUI()
			if f.cardOpen and OPEN then closeCard() else SB.Close() end
			return
		end
		if OPEN and f.cardK ~= (f.cardOpen and 1 or 0) then
			f.cardK = math.Approach(f.cardK, f.cardOpen and 1 or 0, FrameTime() * 4.5)
			placeList()
		end
		if not SB.dirty and RealTime() < nextCheck then return end
		nextCheck = RealTime() + (SB.sort and 1 or 0.3)
		SB.dirty = nil
		local groups = buildGroups()
		local s = sig(groups)
		if s ~= signature then
			signature = s
			rebuild(groups)
			if SB.selected and not IsValid(SB.selected) then
				if OPEN then closeCard() else pick(LocalPlayer()) end
			end
		end
	end
	f.OnKeyCodePressed = function(_, key) if key == KEY_TAB and newTab() then SB.Close() end end
	-- never an empty card: the last player picked, or yourself
	-- (the open model starts with the whole list, and the card only comes with a click)
	if OPEN then SB.selected = nil else pick(IsValid(SB.selected) and SB.selected or LocalPlayer()) end
	UI.Sound("open")
	SB.MusicPlay()
end

function SB.Close()
	-- quick fade out (the cursor goes away at once)
	local f = SB.frame
	SB.frame = nil
	SB.Keep(false)
	if IsValid(f) then
		f:SetMouseInputEnabled(false)
		f:SetKeyboardInputEnabled(false)
		f.Think = nil
		f:AlphaTo(0, 0.1, 0, function() if IsValid(f) then f:Remove() end end)
	end
	CloseDermaMenus()
	SB.MusicPause()
end

-- TAB was released: closes, unless the padlock (or a text box) keeps it open
function SB.Release()
	if SB.kept and IsValid(SB.frame) then return end
	SB.Close()
end

-- ------------------------------------------------------------------ music (TAB, menu, F4)
-- One music for the three screens: it fades in when one of them opens, keeps
-- playing while you go from one to another and fades out when the last closes.
-- It starts where it stopped last time.
local musicVar = CreateClientConVar("praetor_tab_music", "1", true, false, "Music while the Praetor TAB is open (0 = off)", 0, 1)
CreateClientConVar("praetor_menu_music", "1", true, false, "Music while the Praetor menu is open (0 = off)", 0, 1)
CreateClientConVar("praetor_f4_music", "1", true, false, "Music while the Praetor F4 menu is open (0 = off)", 0, 1)
local station, stationSrc, fade, want = nil, nil, 0, false
local owners = {}
-- screen -> server setting + player option
local MUSIC = {
	tab = { "tab_music", "praetor_tab_music" },
	menu = { "menu_music", "praetor_menu_music" },
	f4 = { "f4_music", "praetor_f4_music" },
}

local function musicSrc()
	local u = P.Trim(tostring(P.Setting("tab_music_url") or ""))
	if u:find("^https?://") then return u end
	return "sound/praetor/music/tab.mp3"
end

local function musicVol() return math.Clamp((tonumber(P.Setting("tab_music_vol")) or 30) / 100, 0, 1) end

local function allowed(who)
	local m = MUSIC[who]
	if not m or not P.Setting(m[1]) then return false end
	local cv = GetConVar(m[2])
	return not cv or cv:GetBool()
end

local function update()
	want = false
	for who in pairs(owners) do
		if allowed(who) then want = true break end
	end
	if not want then return end
	local src = musicSrc()
	if IsValid(station) and stationSrc == src then
		if station:GetState() ~= GMOD_CHANNEL_PLAYING then station:Play() end
		return
	end
	if stationSrc == src and not IsValid(station) then return end -- still loading
	if IsValid(station) then station:Stop() end
	station, stationSrc = nil, src
	local cb = function(ch)
		if not IsValid(ch) then stationSrc = nil return end
		if stationSrc ~= src then ch:Stop() return end
		station = ch
		ch:EnableLooping(true)
		ch:SetVolume(0)
		if want then ch:Play() else ch:Pause() end
	end
	if src:find("^https?://") then sound.PlayURL(src, "noblock noplay", cb) else sound.PlayFile(src, "noplay", cb) end
end

-- P.Music("menu", true) when a screen opens, P.Music("menu", false) when it closes
function P.Music(who, on)
	owners[who] = on and true or nil
	update()
end

function SB.MusicPlay() P.Music("tab", true) end
function SB.MusicPause() P.Music("tab", false) end

hook.Add("Think", "Praetor.TabMusic", function()
	-- a screen that went away without saying so (removed by another addon)
	if owners.menu and not IsValid(P.Menu) then P.Music("menu", false) end
	if owners.f4 and not (P.F4 and IsValid(P.F4.frame)) then P.Music("f4", false) end
	if not IsValid(station) then return end
	local target = want and musicVol() or 0
	fade = math.Approach(fade, target, FrameTime() * 1.2)
	station:SetVolume(fade)
	if not want and fade <= 0 and station:GetState() == GMOD_CHANNEL_PLAYING then station:Pause() end
end)

for _, m in pairs(MUSIC) do
	cvars.AddChangeCallback(m[2], function() update() end, "Praetor.Music")
end

-- DarkRP comes with FAdmin, whose scoreboard hook also answers TAB; hooks run in
-- no fixed order, so sometimes FAdmin's board opened instead of this one. While
-- Praetor's scoreboard is on, TAB is answered here before any other hook.
local guarded
local function installTabGuard()
	if hook.Call == guarded then return end
	local orig = hook.Call
	guarded = function(name, gm, ...)
		if (name == "ScoreboardShow" or name == "ScoreboardHide") and P.Setting and P.Setting("scoreboard") then
			local ok, err = pcall(name == "ScoreboardShow" and SB.Open or SB.Release)
			if ok then return true end
			ErrorNoHalt("[Praetor] scoreboard: " .. tostring(err) .. "\n")
		end
		return orig(name, gm, ...)
	end
	hook.Call = guarded
end
installTabGuard()
hook.Add("InitPostEntity", "Praetor.TabGuard", installTabGuard)
timer.Create("Praetor.TabGuard", 30, 0, installTabGuard)

hook.Add("ScoreboardShow", "Praetor.Scoreboard", function()
	if not P.Setting("scoreboard") then return end
	SB.Open()
	return true
end)

hook.Add("ScoreboardHide", "Praetor.Scoreboard", function()
	if not P.Setting("scoreboard") then return end
	SB.Release()
	return true
end)
