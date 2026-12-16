-- Praetor: what each player is doing, for the tag over the head and the TAB.
--   * this client tells the server what it sees of itself: the game window in the background,
--     the pause menu, the console, the props menu (Q), the C menu, F4, the TAB, another menu,
--     the camera. Only those flags go, never what is on the screen;
--   * the server knows the rest: AFK, a connection that stopped, DarkRP wanted and arrested,
--     Praetor jail, frozen, muted, on duty, in a support room;
--   * P.Status(ply) puts it all in order, the most important first, with the time of each one.
local P = Praetor
local UI = P.UI
local C = UI.C

-- the same bits as sv_users.lua
local B = { out = 1, pause = 2, console = 4, spawn = 8, context = 16, f4 = 32, tab = 64, menu = 128, camera = 256 }
P.StatusBits = B

local function visible(p) return IsValid(p) and p:IsVisible() end

local function mine()
	local s = 0
	if not system.HasFocus() then s = s + B.out end
	if gui.IsGameUIVisible() then s = s + B.pause end
	if gui.IsConsoleVisible() then s = s + B.console end
	if visible(g_SpawnMenu) then s = s + B.spawn end
	if visible(g_ContextMenu) then s = s + B.context end
	local f4 = (P.F4 and visible(P.F4.frame)) or (DarkRP and DarkRP.getF4MenuPanel and visible(DarkRP.getF4MenuPanel()))
	if f4 then s = s + B.f4 end
	if P.Scoreboard and visible(P.Scoreboard.frame) then s = s + B.tab end
	-- any other window with the mouse free (not the chat: that one is the "typing" bubble)
	if s == 0 and vgui.CursorVisible() and not (P.ChatBox and P.ChatBox.IsOpen and P.ChatBox.IsOpen()) and not P.ChatIsOpen then s = s + B.menu end
	local me = LocalPlayer()
	local w = IsValid(me) and me:GetActiveWeapon()
	if IsValid(w) and w:GetClass() == "gmod_camera" then s = s + B.camera end
	return s
end

-- sent when it changes and stays the same for a moment (a quick flick of a menu is nothing);
-- leaving the game goes at once
local sent, seen, seenAt, sentAt = 0, 0, 0, 0
timer.Create("Praetor.Status", 0.2, 0, function()
	if not IsValid(LocalPlayer()) or not P.Synced then return end
	local s = mine()
	if s ~= seen then seen, seenAt = s, RealTime() end
	if s == sent then return end
	local ready = RealTime() - seenAt >= 0.35 or bit.band(s, B.out) ~= bit.band(sent, B.out)
	if ready and RealTime() - sentAt > 0.25 then
		sent, sentAt = s, RealTime()
		P.Request("pstate", { s = s })
	end
end)

-- ------------------------------------------------------------------ reading it

-- "12s", "3m 05s", "1h 04m"
function P.ShortTime(secs)
	secs = math.max(0, math.floor(secs))
	if secs < 60 then return secs .. "s" end
	if secs < 3600 then return string.format("%dm %02ds", math.floor(secs / 60), secs % 60) end
	return string.format("%dh %02dm", math.floor(secs / 3600), math.floor(secs % 3600 / 60))
end
-- "1:52"
local function clock(secs)
	secs = math.max(0, math.ceil(secs))
	if secs >= 3600 then return string.format("%d:%02d:%02d", math.floor(secs / 3600), math.floor(secs % 3600 / 60), secs % 60) end
	return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end
P.ClockTime = clock

-- the state of the game, one at a time: { key, text, icon, colour, dark text?, since }
local GAME = {
	{ "console", B.console, "terminal", "st_console", C.sky },
	{ "pause", B.pause, "gear", "st_pause", C.sky },
	{ "spawn", B.spawn, "box", "st_spawn", C.sky },
	{ "context", B.context, "wrench", "st_context", C.sky },
	{ "f4", B.f4, "brief", "st_f4", C.sky },
	{ "tab", B.tab, "players", "st_tab", C.sky },
	{ "menu", B.menu, "rows", "st_menu", C.sky },
	{ "camera", B.camera, "image", "st_camera", C.laurel },
}

-- Everything about one player, most important first. Each item:
--   { key, text, icon, colour, banner = true (wanted, arrested, jail), sub = second line }
-- `dim` = true when the player is not really there (the tag gets lighter).
function P.Status(ply)
	local out, dim = {}, false
	local s = P.Setting
	local now = CurTime()
	local function add(t) out[#out + 1] = t return t end

	-- banners: the things everyone near needs to know
	if s("overhead_rp") ~= false and P.IsDarkRP() and ply.getDarkRPVar then
		if ply:getDarkRPVar("wanted") then
			local endT = ply:GetNW2Float("pr_wantedend", 0)
			local txt = P.L("st_wanted")
			if endT > now then txt = txt .. "  ·  " .. clock(endT - now) end
			local reason = ply:getDarkRPVar("wantedReason")
			add({ "wanted", txt, "wanted", C.crimson, banner = true, sub = reason and reason ~= "" and tostring(reason) or nil, blink = true })
		end
		if ply:getDarkRPVar("Arrested") then
			local endT = ply:GetNW2Float("pr_arrestend", 0)
			add({ "arrested", endT > now and P.L("st_arrested_t", { V = clock(endT - now) }) or P.L("st_arrested"), "cuffs", C.amber, banner = true, ink = true })
		end
	end
	if s("overhead_flags") ~= false and ply:GetNW2Bool("pr_jailed", false) then
		local endT = ply:GetNW2Float("pr_jailend", 0)
		add({ "jail", endT > now and P.L("st_jail_t", { V = clock(endT - now) }) or P.L("st_jail"), "jail", Color(112, 82, 200), banner = true })
	end

	-- where the player is: one state, the strongest
	if s("overhead_status") ~= false then
		local bits = ply:GetNW2Int("pr_st", 0)
		local since = ply:GetNW2Float("pr_st_t", now)
		if ply:GetNW2Bool("pr_lag", false) then
			add({ "lag", P.L("st_lag", { V = P.ShortTime(now - ply:GetNW2Float("pr_lag_t", now)) }), "warn", C.crimson })
			dim = true
		elseif bit.band(bits, B.out) ~= 0 then
			add({ "out", P.L("st_out", { V = P.ShortTime(now - since) }), "eye_no", Color(120, 128, 160) })
			dim = true
		elseif P.IsAFK(ply) then
			add({ "afk", P.L("st_afk", { V = P.ShortTime(P.AFKTime(ply)) }), "afk", C.amber, ink = true })
			dim = true
		else
			for _, g in ipairs(GAME) do
				if bit.band(bits, g[2]) ~= 0 then
					add({ g[1], P.L(g[4], { V = P.ShortTime(now - since) }), g[3], g[5], ink = g[5] == C.laurel })
					break
				end
			end
		end
	elseif P.IsAFK(ply) then
		add({ "afk", P.AFKLabel(ply), "afk", C.amber, ink = true })
		dim = true
	end

	-- small seals
	if s("overhead_staff") and P.OnDuty(ply) then add({ "duty", P.L("on_duty"), "shield", C.bronze }) end
	if s("overhead_flags") ~= false then
		if ply:GetNW2Bool("pr_insit", false) then add({ "sit", P.L("st_sit"), "headset", C.sky }) end
		if ply:GetNW2Bool("pr_frozen", false) then add({ "frozen", P.L("st_frozen"), "snow", Color(120, 190, 255), ink = true }) end
		if ply:GetNW2Bool("pr_muted", false) then add({ "muted", P.L("st_muted"), "mic_no", Color(96, 90, 120) }) end
		if ply:GetNW2Bool("pr_gagged", false) then add({ "gagged", P.L("st_gagged"), "bubble_no", Color(96, 90, 120) }) end
	end
	if s("overhead_newbie") ~= false and not ply:IsBot() and P.PlayTime(ply) < 3600 * (tonumber(s("overhead_newbie_h")) or 2) then
		add({ "new", P.L("st_new"), "leaf", C.laurel, ink = true })
	end
	return out, dim
end
