-- Praetor: what this game tells the server so it can spot injected scripts (sv_cheats.lua),
-- and the alert the staff sees. Only names leave the computer: which hooks exist and which
-- file each one came from. No files, pictures or personal data.
local P = Praetor
local UI = P.UI

-- copies taken when the game starts, before anything can replace them
local getinfo, GetConVarC, hookTable = debug.getinfo, GetConVar, hook.GetTable
local NATIVE = {
	{ "render.Capture", function() return render.Capture end }, { "render.CapturePixels", function() return render.CapturePixels end },
	{ "debug.getinfo", function() return debug.getinfo end },
	{ "CUserCmd.SetViewAngles", function() local m = FindMetaTable("CUserCmd") return m and m.SetViewAngles end },
	{ "CUserCmd.SetButtons", function() local m = FindMetaTable("CUserCmd") return m and m.SetButtons end },
}
-- where cheats live: what moves the view and what draws over the screen
local WATCH = { "CreateMove", "StartCommand", "SetupMove", "CalcView", "HUDPaint", "HUDPaintBackground", "DrawOverlay", "PostRenderVGUI", "PreDrawHalos", "PostDrawOpaqueRenderables",
	"PostDrawTranslucentRenderables", "PreDrawEffects", "PostDrawHUD", "RenderScreenspaceEffects", "PostDrawEffects", "PreDrawOpaqueRenderables", "Think", "Tick", "PlayerTick", "entity_killed", "player_hurt" }

local function report()
	local d = { c = 0, l = 0, f = {}, h = {} }
	local c, l = GetConVarC("sv_cheats"), GetConVarC("sv_allowcslua")
	d.c, d.l = c and c:GetInt() or 0, l and l:GetInt() or 0
	for _, n in ipairs(NATIVE) do
		local f = n[2]()
		local i = isfunction(f) and getinfo(f, "S")
		if i and i.what ~= "C" then d.f[#d.f + 1] = n[1] end
	end
	-- console commands whose own name says what they are
	for name in pairs(concommand.GetTable() or {}) do
		local low = tostring(name):lower()
		for _, w in ipairs({ "aimbot", "silentaim", "triggerbot", "wallhack", "spinbot", "norecoil", "nospread", "cheatmenu", "hackmenu" }) do
			if low:find(w, 1, true) then d.k = P.Str(tostring(name), 60) end
		end
	end
	local all = hookTable()
	for _, name in ipairs(WATCH) do
		for id, fn in pairs(all[name] or {}) do
			-- other hook libraries keep a table with the function inside
			if istable(fn) then fn = fn.func or fn.fn or fn[1] end
			if isfunction(fn) and #d.h < 400 then
				local i = getinfo(fn, "S")
				if i and i.what ~= "C" then d.h[#d.h + 1] = { name .. ":" .. P.Str(tostring(id), 40), P.Str(tostring(i.short_src or ""), 90) } end
			end
		end
	end
	return d
end

timer.Create("Praetor.Env", 95, 0, function() if P.Synced then P.Request("env_report", report()) end end)
hook.Add("Praetor.Synced", "Praetor.Env", function()
	hook.Remove("Praetor.Synced", "Praetor.Env")
	timer.Simple(25, function() P.Request("env_report", report()) end)
end)

-- ------------------------------------------------------------------ the alert, for the staff

local C = UI.C
P.On("cheat_alert", function(d)
	local sure = math.Clamp(tonumber(d.sure) or 1, 1, 3)
	local col = sure == 3 and C.crimsonL or sure == 2 and C.amber or C.sky
	local what = P.L("sec_cheat_" .. tostring(d.k))
	UI.Sound("error")
	P.Toast(P.L("cheat_title"), tostring(d.n) .. ": " .. what .. "  (" .. P.L("cheat_sure" .. sure) .. ")", "alert", 12)
	chat.AddText(col, "[" .. P.L("cheat_title") .. "] ", C.ivory, tostring(d.n), C.muted, " - ", C.text, what, C.dim, "  " .. P.L("cheat_sure") .. ": " .. P.L("cheat_sure" .. sure) .. ((tonumber(d.c) or 1) > 1 and "  x" .. d.c or ""))
end)
