-- Praetor menu: custom commands and automations built with blocks (no code).
-- Left: the commands. Right: the editor, with two pages:
--   Blocks  a free workspace (drag the background to move, wheel to zoom). Blocks snap into
--           each other like puzzle pieces: under another block or inside the mouth of "if",
--           "repeat"... The stack under the start block is what runs; other stacks can be
--           left loose anywhere (they are kept, and never run). Dropping on the palette deletes.
--   Rules   who can use it, cooldowns, price, aliases, colour.
-- The start block says when it runs (a !command, a player joining, dying, a word in the
-- chat, every few minutes). "Test" runs what is in the editor on you, even before saving,
-- and lights up the blocks that ran.
local P = Praetor
local UI = P.UI
local C = UI.C
local S = P.S

local MAX_BLOCKS = 120

-- ------------------------------------------------------------------ what the blocks do on the screen (everyone)

local center
P.On("custom_fx", function(d)
	if d.k == "toast" then P.Toast("!" .. tostring(d.id or ""), tostring(d.t or ""), "info", 6)
	elseif d.k == "center" then center = { t = tostring(d.t or ""), at = RealTime() }
	elseif d.k == "sound" and isstring(d.p) then surface.PlaySound(d.p) end
end)
hook.Add("HUDPaint", "Praetor.CustomCenter", function()
	if not center then return end
	local age = RealTime() - center.at
	if age > 4 then center = nil return end
	local a = math.min(1, age * 5, (4 - age) * 2)
	local k = UI.EaseBack(math.min(1, age / 0.35))
	local y = ScrH() * 0.3 - (1 - k) * S(30)
	draw.SimpleText(center.t, "Praetor.Hero", ScrW() / 2 + S(3), y + S(3), Color(C.ink.r, C.ink.g, C.ink.b, 230 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(center.t, "Praetor.Hero", ScrW() / 2, y, Color(255, 255, 255, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

-- ------------------------------------------------------------------ the blocks

-- palette sections: colour, icon and the blocks in it
local CATS = {
	{ id = "msg", col = Color(76, 132, 255), icon = "bubble", blocks = { "msg_all", "msg_target", "msg_caller", "msg_staff", "announce", "toast", "center", "sound", "sound_all" } },
	{ id = "player", col = Color(52, 172, 98), icon = "user", blocks = { "hp", "heal", "damage", "armor", "give", "ammo", "strip_one", "strip", "respawn", "god", "cloak", "noclip", "freeze", "ignite", "extinguish", "launch", "slap", "speed", "jump", "gravity", "scale", "model", "color" } },
	{ id = "fx", col = Color(226, 92, 168), icon = "confetti", blocks = { "effect", "flash", "shake" } },
	{ id = "move", col = Color(28, 164, 186), icon = "portal", blocks = { "bring", "goto", "return", "tp_pos" } },
	{ id = "punish", col = Color(214, 64, 82), icon = "hammer", blocks = { "slay", "kick", "ban", "jail", "mute" } },
	{ id = "darkrp", col = Color(212, 152, 36), icon = "brief", blocks = { "setjob", "money", "wanted", "unwanted", "arrest", "unarrest", "license" }, darkrp = true },
	{ id = "control", col = Color(236, 118, 40), icon = "reload", blocks = { "if", "each", "targets", "repeat", "wait", "call", "stop" } },
	{ id = "var", col = Color(240, 96, 56), icon = "notebook", blocks = { "var_set", "var_add" } },
	{ id = "adv", col = Color(132, 96, 220), icon = "terminal", blocks = { "run", "log", "discord", "console" } },
}
local CAT_OF = {}
for _, c in ipairs(CATS) do for _, b in ipairs(c.blocks) do CAT_OF[b] = c end end

local ICON = {
	msg_all = "bubble", msg_target = "envelope", msg_caller = "reply", msg_staff = "shield", announce = "megaphone", toast = "bell", center = "title",
	sound = "music", sound_all = "broadcast",
	hp = "heart", heal = "heart_plus", damage = "skull", armor = "vest", give = "gun", ammo = "box", strip_one = "gun_no", strip = "gun_no",
	respawn = "heart_plus", god = "halo", cloak = "ghost", noclip = "ghost_no", freeze = "snow", ignite = "flame", extinguish = "drop",
	launch = "rocket", slap = "hand", speed = "speed", jump = "jump", gravity = "anchor", scale = "scale", model = "user", color = "drop",
	effect = "confetti", flash = "eye", shake = "bolt",
	bring = "magnet", ["goto"] = "pin", ["return"] = "undo", tp_pos = "portal",
	slay = "skull", kick = "door", ban = "hammer", jail = "jail", mute = "bubble_no",
	setjob = "brief", money = "coin", wanted = "wanted", unwanted = "check", arrest = "cuffs", unarrest = "cuffs_ok", license = "permit",
	["if"] = "key", each = "players", targets = "target", ["repeat"] = "reload", wait = "clock", call = "link", stop = "stop",
	var_set = "notebook", var_add = "notebook",
	run = "bolt", log = "scroll", discord = "discord", console = "terminal",
}

-- parameters each block asks for (same rules as sv_custom.lua)
local FIELDS = {
	msg_all = { "text", "color" }, msg_target = { "text", "color" }, msg_caller = { "text", "color" }, msg_staff = { "text", "color" },
	announce = { "text" }, toast = { "text" }, center = { "text" }, sound = { "path" }, sound_all = { "path" },
	hp = { "n" }, heal = { "n" }, damage = { "n" }, armor = { "n" }, give = { "class" }, ammo = { "n" }, strip_one = { "class" },
	freeze = { "on" }, god = { "on" }, cloak = { "on" }, noclip = { "on" }, ignite = { "n" }, launch = { "n" }, slap = { "n" },
	speed = { "n" }, jump = { "n" }, gravity = { "n" }, scale = { "n" }, model = { "mdl" }, color = { "color" },
	effect = { "fx" }, flash = { "color", "n" }, shake = { "n" },
	tp_pos = { "pos" }, kick = { "text" }, ban = { "min", "text" }, jail = { "min" }, mute = { "min" },
	setjob = { "job" }, money = { "n" }, wanted = { "text" }, arrest = { "min" }, license = { "on" },
	["if"] = { "cond" }, targets = { "who" }, ["repeat"] = { "n" }, wait = { "n" }, call = { "cmd" },
	var_set = { "var", "text" }, var_add = { "var", "text" },
	run = { "text" }, log = { "text" }, discord = { "text" }, console = { "text" },
}
local HOLDS = { ["if"] = true, each = true, ["repeat"] = true, targets = true }

local CONDS = { "alive", "dead", "staff", "is_caller", "is_bot", "noclip", "vehicle", "duty", "afk", "rank", "hp_below", "armor_below", "has_weapon", "near", "compare", "money_atleast", "job", "wanted", "arrested", "chance", "arg_set" }
local COND_VALUE = { rank = "rank", hp_below = "n", armor_below = "n", money_atleast = "n", job = "job", has_weapon = "class", near = "n", chance = "n", arg_set = "i" }
local FX = { "sparks", "explosion", "magic", "pop", "energy", "dispel" }
local WHO = { "all", "alive", "dead", "staff", "others", "near", "random", "caller" }
local OPS = { { "eq", "=" }, { "ne", "≠" }, { "gt", ">" }, { "lt", "<" }, { "ge", "≥" }, { "le", "≤" }, { "has", "∋" } }
local OP_SIGN = {}
for _, o in ipairs(OPS) do OP_SIGN[o[1]] = o[2] end
local TRIGGERS = {
	{ "cmd", "bubble" }, { "join", "door" }, { "spawn", "heart_plus" }, { "death", "skull" }, { "chat", "reply" }, { "timer", "clock" },
}
local TRIGGER_ICON = {}
for _, t in ipairs(TRIGGERS) do TRIGGER_ICON[t[1]] = t[2] end

local function newBlock(t)
	local me = IsValid(LocalPlayer()) and LocalPlayer():GetPos() or Vector()
	local d = {
		msg_all = { text = P.L("cuh_text") }, msg_target = { text = P.L("cuh_text") }, msg_caller = { text = P.L("cuh_text") }, msg_staff = { text = P.L("cuh_text") },
		announce = { text = P.L("cuh_text") }, toast = { text = P.L("cuh_text") }, center = { text = P.L("cuh_text") },
		hp = { n = 100 }, heal = { n = 25 }, damage = { n = 10 }, armor = { n = 100 }, give = { class = "weapon_crowbar" }, ammo = { n = 60 },
		strip_one = { class = "weapon_crowbar" }, freeze = { on = true }, god = { on = true }, cloak = { on = true }, noclip = { on = true },
		ignite = { n = 5 }, launch = { n = 800 }, slap = { n = 5 }, speed = { n = 2 }, jump = { n = 400 }, gravity = { n = 0.5 }, scale = { n = 1.5 },
		model = { mdl = "models/player/kleiner.mdl" }, color = { c = { r = 142, g = 98, b = 255 } },
		effect = { fx = "sparks" }, flash = { c = { r = 255, g = 255, b = 255 }, n = 1 }, shake = { n = 8 },
		sound = { path = "buttons/bell1.wav" }, sound_all = { path = "buttons/bell1.wav" },
		kick = { text = "" }, ban = { min = 60, text = "" }, jail = { min = 5 }, mute = { min = 5 },
		setjob = { job = "" }, money = { n = 100 }, wanted = { text = "" }, arrest = { min = 2 }, license = { on = true },
		var_set = { var = "x", text = "1" }, var_add = { var = "x", text = "1" },
		run = { text = "" }, log = { text = "" }, discord = { text = "" }, wait = { n = 1 }, console = { text = "" }, call = { cmd = "" },
		tp_pos = { pos = { math.floor(me.x), math.floor(me.y), math.floor(me.z) } },
		["if"] = { cond = { k = "alive" }, body = {}, els = {} }, each = { body = {} }, ["repeat"] = { n = 3, body = {} },
		targets = { who = "all", n = 300, body = {} },
	}
	local b = table.Copy(d[t] or {})
	b.t = t
	return b
end

local function countBlocks(list)
	local n = 0
	for _, a in ipairs(list or {}) do n = n + 1 + countBlocks(a.body) + countBlocks(a.els) end
	return n
end

local function rankName(r)
	local rk = P.Ranks[r or ""]
	return rk and (rk.display or rk.name) or tostring(r or "?")
end

local function condText(c)
	c = c or { k = "alive" }
	if c.k == "compare" then
		local t = (c.a ~= "" and c.a or "?") .. " " .. (OP_SIGN[c.op] or "=") .. " " .. (c.b ~= "" and c.b or "?")
		return c.neg and (P.L("cond_not") .. " " .. t) or t
	end
	local args = { V = c.n or c.i or "", S = c.k == "rank" and rankName(c.rank) or (c.job or c.class or "") }
	local t = P.L("cond_" .. c.k, args)
	if c.neg then t = P.L("cond_not") .. " " .. t end
	return t
end

-- what a block shows: its label and its values
local function blockSegs(a)
	local t = a.t
	local pill
	if t == "if" then pill = condText(a.cond)
	elseif t == "repeat" then pill = (a.n or 1) .. "x"
	elseif t == "targets" then pill = P.L("who_" .. (a.who or "all"), { V = a.n or 0 })
	elseif t == "wait" or t == "ignite" or t == "flash" then pill = (a.n or 0) .. " s"
	elseif t == "speed" or t == "scale" or t == "gravity" then pill = "x" .. (a.n or 1)
	elseif t == "ban" then pill = ((a.min or 0) > 0 and P.FormatDuration(a.min) or P.L("ui_perm")) .. ((a.text or "") ~= "" and ("  -  " .. a.text) or "")
	elseif t == "jail" or t == "mute" or t == "arrest" then pill = (a.min or 0) > 0 and P.FormatDuration(a.min) or P.L("ui_perm")
	elseif t == "freeze" or t == "god" or t == "cloak" or t == "noclip" or t == "license" then pill = a.on == false and P.L("off") or P.L("on")
	elseif t == "tp_pos" then pill = table.concat(a.pos or { 0, 0, 0 }, " ")
	elseif t == "run" then pill = "!" .. (a.text or "")
	elseif t == "call" then pill = a.cmd ~= "" and ("!" .. a.cmd) or "?"
	elseif t == "effect" then pill = P.L("fx_" .. (a.fx or "sparks"))
	elseif t == "var_set" then pill = (a.var or "x") .. " = " .. (a.text or "")
	elseif t == "var_add" then pill = (a.var or "x") .. " + " .. (a.text or "")
	elseif a.text ~= nil then pill = a.text ~= "" and a.text or "-"
	elseif a.n ~= nil then pill = tostring(a.n)
	elseif a.class then pill = a.class
	elseif a.mdl then pill = a.mdl ~= "" and a.mdl or "-"
	elseif a.path then pill = a.path ~= "" and a.path or "-"
	elseif a.job then pill = a.job ~= "" and a.job or "-"
	end
	return P.L("blk_" .. t), pill, (t == "color" or t == "flash" or (a.c and FIELDS[t] and table.HasValue(FIELDS[t], "color"))) and a.c or nil
end

local function triggerText(d)
	local tr = d.trigger or { k = "cmd" }
	if tr.k == "cmd" then
		local parts = { "!" .. (d.id ~= "" and d.id or "...") }
		for i, a in ipairs(d.args or {}) do parts[#parts + 1] = (a.optional and "[" or "<") .. (a.hint or a.type) .. (a.optional and "]" or ">") end
		return P.L("cu_hat"), table.concat(parts, " ")
	end
	if tr.k == "timer" then return P.L("trg_timer_hat"), P.L("trg_minutes", { V = tr.n or 10 }) end
	if tr.k == "chat" then return P.L("trg_chat_hat"), "\"" .. (tr.word or "") .. "\"" end
	return P.L("trg_" .. tr.k .. "_hat"), nil
end

-- the variables a script sets, for the placeholder chips
local function varsOf(list, out)
	out = out or {}
	for _, a in ipairs(list or {}) do
		if (a.t == "var_set" or a.t == "var_add") and a.var and not table.HasValue(out, a.var) then out[#out + 1] = a.var end
		varsOf(a.body, out)
		varsOf(a.els, out)
	end
	return out
end

-- ------------------------------------------------------------------ editing one block (a window)

-- small buttons that put a placeholder where the text cursor is
local PLACE = { "{caller}", "{target}", "{1}", "{2}", "{3}", "{hp}", "{armor}", "{money}", "{job}", "{rank}", "{players}", "{map}", "{time}", "{rand:1-10}" }
local function chips(parent, getEntry, vars)
	local box = vgui.Create("DPanel", parent)
	box:Dock(TOP)
	box:DockMargin(0, S(6), 0, 0)
	box.Paint = nil
	local list = table.Copy(PLACE)
	for _, v in ipairs(vars or {}) do list[#list + 1] = "{" .. v .. "}" end
	local btns = {}
	for _, ph in ipairs(list) do
		local b = vgui.Create("DButton", box)
		b:SetText("")
		surface.SetFont("Praetor.Tiny")
		b:SetSize(surface.GetTextSize(ph) + S(14), S(22))
		local isVar = not table.HasValue(PLACE, ph)
		b.Paint = function(s, w, h)
			UI.Round(0, 0, w, h, h / 2, s:IsHovered() and C.hover or C.panel2, isVar and Color(240, 96, 56) or C.line)
			UI.Text(ph, "Praetor.Tiny", w / 2, h / 2, isVar and Color(255, 170, 140) or C.bronzeL, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		b.DoClick = function()
			local e = getEntry()
			if not IsValid(e) then return end
			local t, pos = e:GetValue(), e:GetCaretPos()
			local chars = P.Chars(t)
			local before = table.concat(chars, "", 1, math.min(pos, #chars))
			local after = table.concat(chars, "", math.min(pos, #chars) + 1)
			e:SetValue(before .. ph .. after)
			e:RequestFocus()
			e:SetCaretPos(pos + utf8.len(ph))
			UI.Sound("click")
		end
		btns[#btns + 1] = b
	end
	box.PerformLayout = function(s, w)
		local x, y = 0, 0
		for _, b in ipairs(btns) do
			if x + b:GetWide() > w and x > 0 then x, y = 0, y + S(26) end
			b:SetPos(x, y)
			x = x + b:GetWide() + S(4)
		end
		local th = y + S(22)
		if s:GetTall() ~= th then s:SetTall(th) end
	end
	return box
end

local function editBlock(a, onDone, ctx)
	local fields = FIELDS[a.t] or {}
	if #fields == 0 then return false end
	a = table.Copy(a)
	local cat = CAT_OF[a.t] or CATS[1]
	local m = UI.Modal(P.L("blk_" .. a.t), S(500), S(a.t == "if" and 420 or 440))
	local sc = UI.Scroll(m.body)
	sc:Dock(FILL)
	-- what the block does, in a line, with its colour
	local head = vgui.Create("DPanel", sc)
	head:Dock(TOP)
	head:SetTall(S(46))
	head:DockMargin(0, 0, S(6), S(4))
	head.Paint = function(_, w, h)
		UI.Round(0, 0, w, h, S(10), Color(cat.col.r, cat.col.g, cat.col.b, 40), cat.col)
		UI.Round(S(7), S(7), h - S(14), h - S(14), S(7), cat.col)
		UI.Icon(ICON[a.t] or "bolt", S(7) + (h - S(14) - 16) / 2, (h - 16) / 2, 16)
		UI.Text(UI.Fit(P.L("blkd_" .. a.t, nil, ""), "Praetor.Small", w - h - S(10)), "Praetor.Small", h + S(4), h / 2, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	local getters, lastText = {}, nil
	local function label(t)
		local l = UI.Label(sc, t, "Praetor.SmallB", C.muted)
		l:Dock(TOP)
		l:DockMargin(0, S(8), 0, S(3))
	end
	local function entry(ph, val)
		local e = UI.Entry(sc, ph, val)
		e:Dock(TOP)
		e:DockMargin(0, 0, S(6), 0)
		return e
	end
	for _, f in ipairs(fields) do
		if f == "cond" then
			a.cond = a.cond or { k = "alive" }
			label(P.L("cu_cond"))
			local opts = {}
			for _, k in ipairs(CONDS) do
				if (k ~= "money_atleast" and k ~= "job" and k ~= "wanted" and k ~= "arrested") or P.IsDarkRP() then opts[#opts + 1] = { k, P.L("condk_" .. k) } end
			end
			local holder = vgui.Create("DPanel", sc)
			local ctl, kind
			local function valField()
				holder:Clear()
				kind = a.cond.k == "compare" and "compare" or COND_VALUE[a.cond.k]
				holder:SetTall(kind == "compare" and S(104) or (kind and S(62) or 1))
				if not kind then return end
				if kind == "compare" then
					local l = UI.Label(holder, P.L("cuf_compare"), "Praetor.SmallB", C.muted)
					l:Dock(TOP)
					l:DockMargin(0, S(8), 0, S(3))
					local row = vgui.Create("DPanel", holder)
					row:Dock(TOP)
					row:SetTall(S(34))
					row.Paint = nil
					local ea = UI.Entry(row, "{hp}", a.cond.a or "")
					local op = UI.Combo(row, OPS, a.cond.op or "eq")
					local eb = UI.Entry(row, "50", a.cond.b or "")
					row.PerformLayout = function(_, w)
						local ow = S(70)
						local half = math.floor((w - ow - S(12)) / 2)
						ea:SetPos(0, 0) ea:SetSize(half, S(34))
						op:SetPos(half + S(6), 0) op:SetSize(ow, S(34))
						eb:SetPos(half + ow + S(12), 0) eb:SetSize(w - half - ow - S(12), S(34))
					end
					ea.OnGetFocus = function() lastText = ea end
					eb.OnGetFocus = function() lastText = eb end
					lastText = ea
					ctl = { ea, op, eb }
					local hint = UI.Label(holder, P.L("cu_compare_hint"), "Praetor.Tiny", C.dim)
					hint:Dock(TOP)
					hint:DockMargin(0, S(4), 0, 0)
					return
				end
				local l = UI.Label(holder, P.L("cuf_" .. kind), "Praetor.SmallB", C.muted)
				l:Dock(TOP)
				l:DockMargin(0, S(8), 0, S(3))
				if kind == "rank" then
					local ro = {}
					for _, r in ipairs(P.SortedRanks()) do ro[#ro + 1] = { r.name, r.display or r.name } end
					ctl = UI.Combo(holder, ro, a.cond.rank or "user")
				elseif kind == "i" then
					ctl = UI.Combo(holder, { { "1", "{1}" }, { "2", "{2}" }, { "3", "{3}" } }, tostring(a.cond.i or 1))
				elseif kind == "job" or kind == "class" then
					ctl = UI.Entry(holder, kind == "job" and "medic" or "weapon_ar2", a.cond[kind] or "")
				else
					ctl = UI.Entry(holder, "0", a.cond.n and tostring(a.cond.n) or "")
					ctl:SetNumeric(true)
				end
				ctl:Dock(TOP)
			end
			local k = UI.Combo(sc, opts, a.cond.k, function(v) a.cond = { k = v, neg = a.cond.neg } valField() end)
			k:Dock(TOP)
			k:DockMargin(0, 0, S(6), 0)
			holder:Dock(TOP)
			holder.Paint = nil
			valField()
			local neg = UI.Switch(sc, P.L("cu_cond_neg"), nil, a.cond.neg == true, function(v) a.cond.neg = v or nil end)
			neg:Dock(TOP)
			neg:DockMargin(0, S(8), S(6), 0)
			getters.cond = function()
				if not kind then return end
				if kind == "compare" then
					local _, op = ctl[2]:GetSelected()
					a.cond.a, a.cond.op, a.cond.b = ctl[1]:GetValue(), op or "eq", ctl[3]:GetValue()
				elseif kind == "rank" then local _, v = ctl:GetSelected() a.cond.rank = v
				elseif kind == "i" then local _, v = ctl:GetSelected() a.cond.i = tonumber(v) or 1
				elseif kind == "job" or kind == "class" then a.cond[kind] = ctl:GetValue()
				else a.cond.n = tonumber(ctl:GetValue()) end
			end
		elseif f == "who" then
			label(P.L("cuf_who"))
			local opts = {}
			for _, w in ipairs(WHO) do opts[#opts + 1] = { w, P.L("whok_" .. w) } end
			local nrow
			local w = UI.Combo(sc, opts, a.who or "all", function(v) a.who = v if IsValid(nrow) then nrow:SetVisible(v == "near" or v == "random") sc:InvalidateLayout() end end)
			w:Dock(TOP)
			w:DockMargin(0, 0, S(6), 0)
			nrow = vgui.Create("DPanel", sc)
			nrow:Dock(TOP)
			nrow:SetTall(S(64))
			nrow.Paint = nil
			local l = UI.Label(nrow, P.L("cuf_who_n"), "Praetor.SmallB", C.muted)
			l:Dock(TOP)
			l:DockMargin(0, S(8), 0, S(3))
			local e = UI.Entry(nrow, "300", tostring(a.n or 300))
			e:SetNumeric(true)
			e:Dock(TOP)
			e:DockMargin(0, 0, S(6), 0)
			nrow:SetVisible(a.who == "near" or a.who == "random")
			getters.who = function() a.n = tonumber(e:GetValue()) or a.n end
		else
			label(P.L("cuf_" .. f))
			local ctl
			if f == "color" then
				ctl = UI.Swatch(sc, P.ReadColor(a.c, C.bronzeL), function(c) a.c = { r = c.r, g = c.g, b = c.b } end)
			elseif f == "on" then
				ctl = UI.Combo(sc, { { "1", P.L("on") }, { "0", P.L("off") } }, a.on == false and "0" or "1")
				getters[f] = function() local _, v = ctl:GetSelected() a.on = v ~= "0" end
			elseif f == "fx" then
				local o = {}
				for _, x in ipairs(FX) do o[#o + 1] = { x, P.L("fx_" .. x) } end
				ctl = UI.Combo(sc, o, a.fx or "sparks")
				getters[f] = function() local _, v = ctl:GetSelected() a.fx = v or a.fx end
			elseif f == "cmd" then
				local o = {}
				for _, id in ipairs(ctx and ctx.cmds or {}) do if id ~= (ctx and ctx.self) then o[#o + 1] = { id, "!" .. id } end end
				if #o == 0 then o[1] = { "", P.L("cu_no_other") } end
				ctl = UI.Combo(sc, o, a.cmd or "")
				getters[f] = function() local _, v = ctl:GetSelected() a.cmd = v or "" end
			elseif f == "min" then
				ctl = UI.DurationField(sc, a.min and a.min > 0 and (a.min .. "m") or "")
				getters[f] = function() a.min = ctl:GetMinutes() or 0 end
			elseif f == "pos" then
				local p = a.pos or { 0, 0, 0 }
				ctl = entry("x y z", table.concat(p, " "))
				getters[f] = function()
					local t = {}
					for n in ctl:GetValue():gmatch("%-?[%d%.]+") do t[#t + 1] = tonumber(n) end
					a.pos = { t[1] or 0, t[2] or 0, t[3] or 0 }
				end
				local here = UI.Button(sc, P.L("cu_here"), "ghost", "pin", function()
					local pos = LocalPlayer():GetPos()
					ctl:SetValue(math.floor(pos.x) .. " " .. math.floor(pos.y) .. " " .. math.floor(pos.z))
				end)
				here:Dock(TOP)
				here:DockMargin(0, S(4), S(6), 0)
				ctl = nil
			elseif f == "n" then
				ctl = entry("0", a.n and tostring(a.n) or "")
				getters[f] = function() a.n = tonumber(ctl:GetValue()) or a.n end
				ctl = nil
			else
				ctl = entry(P.L("cuh_" .. f, nil, ""), a[f] or "")
				local e = ctl
				getters[f] = function() a[f] = e:GetValue() end
				if f == "text" then
					e.OnGetFocus = function() lastText = e end
					lastText = e
				end
				ctl = nil
			end
			if ctl then
				ctl:Dock(TOP)
				ctl:DockMargin(0, 0, S(6), 0)
			end
		end
	end
	if lastText then chips(sc, function() return lastText end, ctx and ctx.vars) end
	local ok = UI.Button(m.foot, P.L("ui_ok"), "primary", "check", function()
		for _, g in pairs(getters) do g() end
		onDone(a)
		m:Close()
	end)
	ok:Dock(RIGHT)
	ok:SetWide(S(120))
	return true
end

-- the start block: when it runs, and the arguments of a !command
local function editTrigger(d, onDone)
	local tr = table.Copy(d.trigger or { k = "cmd" })
	local args = table.Copy(d.args or {})
	local m = UI.Modal(P.L("cu_trigger_title"), S(620), S(520))
	local cards = vgui.Create("DPanel", m.body)
	cards:Dock(TOP)
	cards:SetTall(S(124))
	cards.Paint = nil
	local detail = vgui.Create("DPanel", m.body)
	detail:Dock(FILL)
	detail:DockMargin(0, S(10), 0, 0)
	detail.Paint = nil
	local ctl = {}
	local function fillDetail()
		detail:Clear()
		ctl = {}
		local intro = UI.Label(detail, P.L("trgd_" .. tr.k), "Praetor.Small", C.muted)
		intro:SetWrap(true)
		intro:SetAutoStretchVertical(true)
		intro:Dock(TOP)
		intro:DockMargin(0, 0, 0, S(8))
		if tr.k == "cmd" then
			local h = UI.Label(detail, P.L("cu_args_sub"), "Praetor.SmallB", C.ivory)
			h:Dock(TOP)
			h:DockMargin(0, 0, 0, S(6))
			for i = 1, 3 do
				local a = args[i] or {}
				local row = vgui.Create("DPanel", detail)
				row:Dock(TOP)
				row:SetTall(S(34))
				row:DockMargin(0, 0, 0, S(6))
				row.Paint = function(_, w, hh) UI.Text("{" .. i .. "}", "Praetor.BodyB", 0, hh / 2, C.bronzeL, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
				local t = UI.Combo(row, { { "", P.L("cu_arg_none") }, { "player", P.L("arg_player") }, { "number", P.L("arg_number") }, { "text", P.L("arg_text") }, { "duration", P.L("arg_time") } }, a.type or "")
				local hint = UI.Entry(row, P.L("cu_arg_name"), a.hint or "")
				local opt = UI.Toggle(row, P.L("optional"), nil, a.optional == true)
				opt:SetFont("Praetor.Small")
				row.PerformLayout = function(_, w)
					t:SetPos(S(36), 0) t:SetSize(S(150), S(34))
					hint:SetPos(S(192), 0) hint:SetSize(w - S(192) - S(126), S(34))
					opt:SetPos(w - S(120), 0) opt:SetSize(S(120), S(34))
				end
				ctl[i] = { t = t, hint = hint, opt = opt }
			end
		elseif tr.k == "chat" or tr.k == "timer" then
			local l = UI.Label(detail, P.L(tr.k == "chat" and "trg_word" or "trg_every"), "Praetor.SmallB", C.ivory)
			l:Dock(TOP)
			l:DockMargin(0, 0, 0, S(4))
			local e = UI.Entry(detail, tr.k == "chat" and P.L("trg_word_ph") or "10", tr.k == "chat" and (tr.word or "") or tostring(tr.n or 10))
			if tr.k == "timer" then e:SetNumeric(true) end
			e:Dock(TOP)
			ctl.value = e
		end
	end
	local btns = {}
	for _, o in ipairs(TRIGGERS) do
		local b = vgui.Create("DButton", cards)
		b:SetText("")
		b.Paint = function(s, w, h)
			local on = tr.k == o[1]
			s.hov = UI.Lerp(s.hov or 0, s:IsHovered() and 1 or 0, 14)
			UI.Round(0, 0, w, h, S(12), on and Color(C.bronze.r, C.bronze.g, C.bronze.b, 60) or P.LerpColor(s.hov, C.panel2, C.hover), on and C.bronze or C.line)
			UI.Icon(o[2], (w - 32) / 2, S(10), 32)
			local t, f = UI.FitFont(P.L("trg_" .. o[1]), "Praetor.SmallB", w - S(10))
			UI.Text(t, f, w / 2, h - S(14), on and C.ivory or C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		b.DoClick = function()
			if tr.k == o[1] then return end
			UI.Sound("tab")
			tr.k = o[1]
			if tr.k == "timer" then tr.n = tr.n or 10 end
			fillDetail()
		end
		btns[#btns + 1] = b
	end
	cards.PerformLayout = function(_, w, h)
		local cols, gap = 3, S(8)
		local bw = math.floor((w - gap * (cols - 1)) / cols)
		local bh = math.floor((h - gap) / 2)
		for i, b in ipairs(btns) do
			b:SetPos(((i - 1) % cols) * (bw + gap), math.floor((i - 1) / cols) * (bh + gap))
			b:SetSize(bw, bh)
		end
	end
	fillDetail()
	local ok = UI.Button(m.foot, P.L("ui_ok"), "primary", "check", function()
		if tr.k == "cmd" then
			local out = {}
			for i = 1, 3 do
				local c = ctl[i]
				local _, t = c.t:GetSelected()
				if t and t ~= "" then
					local h = P.Trim(c.hint:GetValue())
					out[#out + 1] = { type = t, hint = h ~= "" and h or t, optional = c.opt:GetValue() }
				end
			end
			args = out
		elseif tr.k == "chat" then tr.word = P.Trim(ctl.value:GetValue()):lower()
		elseif tr.k == "timer" then tr.n = math.Clamp(math.floor(tonumber(ctl.value:GetValue()) or 10), 1, 1440) end
		if tr.k ~= "chat" then tr.word = nil end
		if tr.k ~= "timer" then tr.n = nil end
		onDone(tr, args)
		m:Close()
	end)
	ok:Dock(RIGHT)
	ok:SetWide(S(120))
end

-- ------------------------------------------------------------------ the workspace

-- sizes of the blocks, in workspace units (times the zoom on the screen)
local BH, ARM, FOOT, MID, EMPTY, HATH, NW = 40, 18, 18, 26, 28, 50, 20

local function shade(c, k) return Color(math.floor(c.r * k), math.floor(c.g * k), math.floor(c.b * k), c.a or 255) end

local function headW(a)
	local label, pill = blockSegs(a)
	surface.SetFont("Praetor.SmallB")
	local w = S(8) + S(28) + S(10) + surface.GetTextSize(label) + S(14)
	if pill then
		surface.SetFont("Praetor.Small")
		w = w + math.min(S(260), surface.GetTextSize(pill) + S(18)) + S(10)
	end
	return math.max(S(170), w)
end

local function newWorkspace(parent, d, opts)
	local ws = vgui.Create("DPanel", parent)
	ws.zoom = 1
	ws.panX, ws.panY = S(40), S(30)
	ws.trace = {}
	local lay = d.layout or {}
	d.layout = lay
	local hat = { hat = true, x = lay.x or 0, y = lay.y or 0, list = d.actions }
	local stacks = { hat }
	for _, st in ipairs(lay.loose or {}) do stacks[#stacks + 1] = { x = st.x or 0, y = st.y or 0, list = st.actions or {} } end
	ws.stacks = stacks
	local entries, slots = {}, {}
	local drag, press, hover, snap

	-- what goes back to the server
	function ws:Save()
		lay.x, lay.y = math.floor(hat.x), math.floor(hat.y)
		lay.loose = {}
		for _, st in ipairs(stacks) do
			if not st.hat and #st.list > 0 then lay.loose[#lay.loose + 1] = { x = math.floor(st.x), y = math.floor(st.y), actions = st.list } end
		end
	end
	function ws:LooseCount()
		local n = 0
		for _, st in ipairs(stacks) do if not st.hat then n = n + countBlocks(st.list) end end
		return n
	end

	-- ---------------------------------------------------------- layout (workspace units)
	local layoutList
	local function layoutBlock(a, list, i, x, y, st, path, depth)
		local e = { a = a, list = list, i = i, x = x, y = y, st = st, path = path, depth = depth, w = headW(a) }
		entries[#entries + 1] = e
		local h = BH
		if HOLDS[a.t] then
			a.body = a.body or {}
			local bh, bw = layoutList(a.body, x + S(ARM), y + S(BH), st, path and (path .. ".b"), depth + 1)
			e.bodyY, e.bodyH = y + S(BH), math.max(S(EMPTY), bh)
			h = S(BH) + e.bodyH
			e.w = math.max(e.w, bw + S(ARM) + S(10))
			if a.t == "if" then
				a.els = a.els or {}
				e.midY = y + h
				local eh, ew = layoutList(a.els, x + S(ARM), y + h + S(MID), st, path and (path .. ".e"), depth + 1)
				e.elsY, e.elsH = y + h + S(MID), math.max(S(EMPTY), eh)
				h = h + S(MID) + e.elsH
				e.w = math.max(e.w, ew + S(ARM) + S(10))
			end
			h = h + S(FOOT)
			e.footY = y + h - S(FOOT)
			e.h = h
		else
			e.h = S(BH)
		end
		return e.h, e.w
	end
	layoutList = function(list, x, y, st, path, depth)
		local y0, w = y, 0
		for i, a in ipairs(list) do
			slots[#slots + 1] = { list = list, i = i, x = x, y = y, st = st }
			local h, bw = layoutBlock(a, list, i, x, y, st, path and (path .. i), depth)
			y = y + h
			w = math.max(w, bw)
		end
		slots[#slots + 1] = { list = list, i = #list + 1, x = x, y = y, st = st, empty = #list == 0 }
		return y - y0, w
	end
	local function layout()
		entries, slots = {}, {}
		for _, st in ipairs(stacks) do
			local y = st.y
			if st.hat then
				st.w = S(320)
				local l1, l2 = triggerText(d)
				surface.SetFont("Praetor.SmallB")
				local tw = surface.GetTextSize(l1)
				surface.SetFont("Praetor.Mono")
				st.w = math.max(st.w, S(56) + tw + (l2 and surface.GetTextSize(l2) + S(30) or 0) + S(20))
				y = y + S(HATH)
			end
			local _, w = layoutList(st.list, st.x, y, st, st.hat and "" or nil, 1)
			st.bw = w
		end
	end

	-- ---------------------------------------------------------- coordinates
	local function toWorld(mx, my) return (mx - ws.panX) / ws.zoom, (my - ws.panY) / ws.zoom end
	local function hitEntry(wx, wy)
		for i = #entries, 1, -1 do
			local e = entries[i]
			if wx >= e.x and wx <= e.x + e.w and wy >= e.y and wy <= e.y + e.h then
				-- inside the mouth of a holding block counts only on its bars
				if not e.bodyY then return e end
				local onArm = wx <= e.x + S(ARM)
				local onHead = wy <= e.y + S(BH)
				local onFoot = wy >= e.footY
				local onMid = e.midY and wy >= e.midY and wy <= e.midY + S(MID)
				if onArm or onHead or onFoot or onMid then return e end
			end
		end
	end
	local function hitHat(wx, wy)
		return wx >= hat.x and wx <= hat.x + hat.w and wy >= hat.y - S(10) and wy <= hat.y + S(HATH)
	end

	-- ---------------------------------------------------------- drawing
	local function drawHead(a, x, y, w, col, hov)
		local label, pill, swatch = blockSegs(a)
		local box = S(BH) - S(12)
		UI.Round(x + S(6), y + S(6), box, box, S(7), shade(col, 0.7))
		UI.Icon(ICON[a.t] or "bolt", x + S(6) + (box - 16) / 2, y + (S(BH) - 16) / 2, 16)
		local tx = x + S(6) + box + S(10)
		draw.SimpleText(label, "Praetor.SmallB", tx + 1, y + S(BH) / 2 + 1, Color(0, 0, 0, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(label, "Praetor.SmallB", tx, y + S(BH) / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if pill then
			surface.SetFont("Praetor.SmallB")
			tx = tx + surface.GetTextSize(label) + S(10)
			local maxW = x + w - tx - S(10)
			if maxW > S(30) then
				local sw = swatch and S(14) or 0
				local txt = UI.Fit(pill, "Praetor.Small", maxW - S(18) - sw)
				surface.SetFont("Praetor.Small")
				local pw = surface.GetTextSize(txt) + S(18) + sw
				UI.Round(tx, y + (S(BH) - S(24)) / 2, pw, S(24), S(12), Color(255, 255, 255, 235))
				if swatch then UI.Round(tx + S(6), y + S(BH) / 2 - S(5), S(10), S(10), S(5), P.ReadColor(swatch, C.bronze), C.ink, 1) end
				UI.Text(txt, "Praetor.Small", tx + S(9) + sw, y + S(BH) / 2, shade(col, 0.45), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end
	end

	-- one block: dark outline everywhere first, then the colour inside, so the arms of
	-- "if" / "repeat" join their bars without seams
	local function drawBlock(e, ghost)
		local a = e.a
		local col = (CAT_OF[a.t] or CATS[1]).col
		local hov = hover == e and 1 or 0
		if hov > 0 then col = P.LerpColor(0.12, col, color_white) end
		local dark = shade(col, 0.55)
		local x, y, w, h = e.x, e.y, e.w, e.h
		local r, t = S(8), math.max(1, S(2))
		local rects = { { x, y, w, S(BH) } }
		if e.bodyY then
			rects[#rects + 1] = { x, y, S(ARM) + r, h }
			rects[#rects + 1] = { x, e.footY, math.max(S(140), w * 0.55), S(FOOT) }
			if e.midY then rects[#rects + 1] = { x, e.midY, math.max(S(140), w * 0.55), S(MID) } end
		end
		if not ghost then for _, q in ipairs(rects) do UI.Round(q[1] + S(2), q[2] + S(4), q[3], q[4], r, Color(0, 0, 0, 90)) end end
		for _, q in ipairs(rects) do UI.Round(q[1], q[2], q[3], q[4], r, dark) end
		-- the tab under the block and the dent on top: the pieces that fit
		UI.Round(x + S(14), y + h - t, S(NW), S(6) + t, S(3), dark)
		for _, q in ipairs(rects) do UI.Round(q[1] + t, q[2] + t, q[3] - t * 2, q[4] - t * 2, r - t, col) end
		if e.bodyY then
			-- the arm is one colour from the head to the foot
			UI.Rect(x + t, y + S(BH) - r, S(ARM) - t, h - S(BH) - S(FOOT) + r * 2, col)
		end
		UI.Round(x + S(14) + t, y + h - t * 2, S(NW) - t * 2, S(6), S(3), col)
		UI.Round(x + S(14), y, S(NW), S(4), S(2), dark)
		drawHead(a, x, y, w, col, hov)
		if e.midY then
			draw.SimpleText(P.L("cu_else"), "Praetor.SmallB", x + S(ARM) + S(10), e.midY + S(MID) / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		-- empty mouths say what to do
		if e.bodyY and #(a.body or {}) == 0 then
			UI.Round(x + S(ARM) + S(4), e.bodyY + S(4), math.max(S(120), w - S(ARM) - S(8)), S(EMPTY) - S(8), S(6), Color(255, 255, 255, 8), Color(255, 255, 255, 30), 1)
			UI.Text(P.L("cu_drop_here"), "Praetor.Tiny", x + S(ARM) + S(12), e.bodyY + S(EMPTY) / 2, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		if e.elsY and #(a.els or {}) == 0 then
			UI.Round(x + S(ARM) + S(4), e.elsY + S(4), math.max(S(120), w - S(ARM) - S(8)), S(EMPTY) - S(8), S(6), Color(255, 255, 255, 8), Color(255, 255, 255, 30), 1)
			UI.Text(P.L("cu_drop_here"), "Praetor.Tiny", x + S(ARM) + S(12), e.elsY + S(EMPTY) / 2, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		-- the test lights up what ran (green) or what did not pass (red)
		local tr = e.path and ws.trace[e.path]
		if tr then
			local age = RealTime() - tr.at
			if age > 0 and age < 4 then
				local k = math.min(1, age * 6) * math.min(1, (4 - age))
				local c = tr.r and C.laurel or C.crimsonL
				UI.Round(x - S(4), y - S(4), w + S(8), S(BH) + S(8), r + S(4), Color(c.r, c.g, c.b, 40 * k), Color(c.r, c.g, c.b, 255 * k), math.max(2, S(3)))
				if tr.x then
					surface.SetFont("Praetor.Tiny")
					local tw = surface.GetTextSize(tr.x) + S(12)
					UI.Round(x + w + S(8), y + S(BH) / 2 - S(10), tw, S(20), S(10), Color(c.r, c.g, c.b, 230 * k))
					UI.Text(tr.x, "Praetor.Tiny", x + w + S(8) + tw / 2, y + S(BH) / 2, Color(C.ink.r, C.ink.g, C.ink.b, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				end
			end
		end
	end

	local function drawHat()
		local x, y, w = hat.x, hat.y, hat.w
		local col = d.col and P.ReadColor(d.col, C.bronze) or C.bronze
		if hover == hat then col = P.LerpColor(0.12, col, color_white) end
		local dark = shade(col, 0.55)
		local t = math.max(1, S(2))
		-- the round top of a start block
		UI.Round(x + S(2), y - S(10) + S(4), S(130), S(30), S(15), Color(0, 0, 0, 90))
		UI.Round(x + S(2), y + S(4), w, S(HATH), S(10), Color(0, 0, 0, 90))
		UI.Round(x, y - S(10), S(130), S(30), S(15), dark)
		UI.Round(x, y, w, S(HATH), S(10), dark)
		UI.Round(x + S(14), y + S(HATH) - t, S(NW), S(6) + t, S(3), dark)
		UI.Round(x + t, y - S(10) + t, S(130) - t * 2, S(30) - t * 2, S(15) - t, col)
		UI.Round(x + t, y + t, w - t * 2, S(HATH) - t * 2, S(10) - t, col)
		UI.Round(x + S(14) + t, y + S(HATH) - t * 2, S(NW) - t * 2, S(6), S(3), col)
		local box = S(HATH) - S(14)
		UI.Round(x + S(7), y + S(7), box, box, S(8), shade(col, 0.7))
		UI.Icon(d.icon or "wrench", x + S(7) + (box - 32) / 2, y + S(7) + (box - 32) / 2, 32)
		local l1, l2 = triggerText(d)
		local tx = x + S(7) + box + S(12)
		draw.SimpleText(l1, "Praetor.SmallB", tx + 1, y + S(HATH) / 2 + 1, Color(0, 0, 0, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(l1, "Praetor.SmallB", tx, y + S(HATH) / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if l2 then
			surface.SetFont("Praetor.SmallB")
			tx = tx + surface.GetTextSize(l1) + S(10)
			surface.SetFont("Praetor.Mono")
			local pw = surface.GetTextSize(l2) + S(20)
			UI.Round(tx, y + (S(HATH) - S(28)) / 2, pw, S(28), S(14), Color(255, 255, 255, 235))
			UI.Text(l2, "Praetor.Mono", tx + S(10), y + S(HATH) / 2, shade(col, 0.4), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		draw.SimpleText(P.L("cu_hat_tag"), "Praetor.Tiny", x + S(12), y - S(2), Color(255, 255, 255, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if #hat.list == 0 then
			UI.Round(x, y + S(HATH) + S(8), S(240), S(34), S(8), Color(255, 255, 255, 8), Color(255, 255, 255, 40), 1)
			UI.Text(P.L("cu_start_here"), "Praetor.Small", x + S(12), y + S(HATH) + S(25), C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	ws.Paint = function(s, w, h)
		layout()
		UI.Round(0, 0, w, h, S(10), Color(13, 12, 22), C.line)
		-- dotted grid that moves with the view
		local step = S(24) * s.zoom
		if step >= 6 then
			surface.SetDrawColor(255, 255, 255, 12)
			local ox, oy = s.panX % step, s.panY % step
			for gx = ox, w, step do
				for gy = oy, h, step do surface.DrawRect(gx, gy, 2, 2) end
			end
		end
		local sx, sy = s:LocalToScreen(0, 0)
		local m = Matrix()
		m:Translate(Vector(sx + s.panX, sy + s.panY, 0))
		m:Scale(Vector(s.zoom, s.zoom, 1))
		m:Translate(Vector(-sx, -sy, 0))
		-- the game cuts a panel before what is drawn is moved and zoomed: that cut is turned off,
		-- and the workspace is cut on the screen, after the move
		local clip = DisableClipping(true)
		render.SetScissorRect(sx + 2, sy + 2, sx + w - 2, sy + h - 2, true)
		cam.PushModelMatrix(m, true)
		drawHat()
		for _, e in ipairs(entries) do if not (drag and e.st == drag.st) then drawBlock(e) end end
		-- where the dragged blocks would go
		if snap then
			UI.Round(snap.x - S(4), snap.y - S(3), S(200), S(6), S(3), C.bronzeL)
			UI.Round(snap.x - S(6), snap.y - S(6), S(12), S(12), S(6), C.bronzeL, C.ink, 1)
		end
		if drag then
			surface.SetAlphaMultiplier(0.92)
			for _, e in ipairs(entries) do if e.st == drag.st then drawBlock(e, true) end end
			surface.SetAlphaMultiplier(1)
		end
		cam.PopModelMatrix()
		render.SetScissorRect(0, 0, 0, 0, false)
		DisableClipping(clip)
		-- bottom line: blocks used and how to use it, on a strip so nothing passes behind the text
		UI.Box(S(9), 2, h - S(28), w - 4, S(26), Color(13, 12, 22), false, false)
		UI.Rect(2, h - S(28), w - 4, 1, C.line)
		local used = countBlocks(d.actions)
		local txt = P.L("cu_blocks", { V = used, M = MAX_BLOCKS })
		UI.Text(txt, "Praetor.Tiny", S(12), h - S(14), used >= MAX_BLOCKS and C.crimsonL or C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetFont("Praetor.Tiny")
		local hx = S(24) + surface.GetTextSize(txt)
		UI.Text(UI.Fit(P.L("cu_ws_hint"), "Praetor.Tiny", w - hx - S(170)), "Praetor.Tiny", hx, h - S(14), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	-- ---------------------------------------------------------- tools on the corner
	local tools = vgui.Create("DPanel", ws)
	tools:SetSize(S(186), S(30))
	tools.Paint = function(_, w, h) UI.Round(0, 0, w, h, S(10), Color(C.panel.r, C.panel.g, C.panel.b, 240), C.line) end
	local function zoomTo(z, cx, cy)
		z = math.Clamp(z, 0.4, 1.6)
		cx, cy = cx or ws:GetWide() / 2, cy or ws:GetTall() / 2
		local wx, wy = toWorld(cx, cy)
		ws.zoom = z
		ws.panX, ws.panY = cx - wx * z, cy - wy * z
	end
	local function center()
		ws.zoom = 1
		ws.panX, ws.panY = S(40) - hat.x, S(62) - hat.y
	end
	ws.Center = center
	-- loose stacks go in a column to the right of the main one
	local function tidy()
		layout()
		local x = hat.x + math.max(hat.w, hat.bw or 0, S(300)) + S(80)
		local y = hat.y
		for _, st in ipairs(stacks) do
			if not st.hat then
				st.x, st.y = x, y
				layout()
				local bottom = st.y
				for _, e in ipairs(entries) do if e.st == st then bottom = math.max(bottom, e.y + e.h) end end
				y = bottom + S(40)
			end
		end
		center()
		UI.Sound("click")
	end
	local tb = {}
	for i, t in ipairs({ { "-", function() zoomTo(ws.zoom - 0.15) end }, { "%", function() center() end }, { "+", function() zoomTo(ws.zoom + 0.15) end }, { "grid", tidy }, { "wide", function() if opts and opts.onWide then opts.onWide() end end } }) do
		local b = vgui.Create("DButton", tools)
		b:SetText("")
		UI.Tip(b, P.L("cu_tool_" .. i))
		b.Paint = function(s, w, h)
			if s:IsHovered() then UI.Round(S(2), S(2), w - S(4), h - S(4), S(8), C.hover) end
			if t[1] == "grid" then UI.Icon("grid", (w - 16) / 2, (h - 16) / 2, 16)
			elseif t[1] == "wide" then
				-- the corners of the screen: more room (the list of commands goes away)
				local n, c, th = S(15), S(5), math.max(1, S(2))
				local ix, iy = math.floor((w - n) / 2), math.floor((h - n) / 2)
				local col = P.CustomWide and C.bronzeL or C.ivory
				for _, q in ipairs({ { ix, iy, 1, 1 }, { ix + n, iy, -1, 1 }, { ix, iy + n, 1, -1 }, { ix + n, iy + n, -1, -1 } }) do
					UI.Rect(q[3] > 0 and q[1] or q[1] - c, q[4] > 0 and q[2] or q[2] - th, c, th, col)
					UI.Rect(q[3] > 0 and q[1] or q[1] - th, q[4] > 0 and q[2] or q[2] - c, th, c, col)
				end
			elseif t[1] == "%" then UI.Text(math.Round(ws.zoom * 100) .. "%", "Praetor.Tiny", w / 2, h / 2, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			else UI.Text(t[1], "Praetor.BodyB", w / 2, h / 2, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
		end
		b.DoClick = function() t[2]() end
		tb[i] = b
	end
	tools.PerformLayout = function(_, w, h)
		local bw = { S(30), S(50), S(30), S(36), S(36) }
		local x = S(2)
		for i, b in ipairs(tb) do b:SetPos(x, 0) b:SetSize(bw[i], h) x = x + bw[i] end
	end
	ws.PerformLayout = function(_, w) tools:SetPos(w - S(194), S(8)) end

	-- ---------------------------------------------------------- moving things
	local function removeStack(st)
		for i, s2 in ipairs(stacks) do if s2 == st then table.remove(stacks, i) return end end
	end

	-- takes `list[i..]` out of where it is: it becomes a floating stack under the mouse
	local function lift(e, wx, wy, onlyOne)
		local moved = {}
		if onlyOne then
			moved[1] = table.remove(e.list, e.i)
		else
			for j = #e.list, e.i, -1 do table.insert(moved, 1, table.remove(e.list, j)) end
		end
		if not e.st.hat and #e.st.list == 0 then removeStack(e.st) end
		local st = { x = e.x, y = e.y, list = moved, floating = true }
		stacks[#stacks + 1] = st
		drag = { st = st, dx = wx - e.x, dy = wy - e.y }
		UI.Sound("click")
	end
	function ws:StartNew(t)
		if countBlocks(d.actions) + self:LooseCount() >= MAX_BLOCKS * 2 then P.Toast(P.L("toast_error"), P.L("cu_full", { V = MAX_BLOCKS }), "warn", 3) return end
		local wx, wy = toWorld(self:ScreenToLocal(gui.MouseX(), gui.MouseY()))
		local st = { x = wx - S(20), y = wy - S(BH) / 2, list = { newBlock(t) }, floating = true }
		stacks[#stacks + 1] = st
		drag = { st = st, dx = S(20), dy = S(BH) / 2 }
	end
	-- a click on a palette block: it goes to the end of the main stack
	function ws:Append(t)
		if countBlocks(d.actions) >= MAX_BLOCKS then P.Toast(P.L("toast_error"), P.L("cu_full", { V = MAX_BLOCKS }), "warn", 3) return end
		table.insert(d.actions, newBlock(t))
		UI.Sound("ok")
	end

	local function findSnap(st)
		local best, bd
		for _, sl in ipairs(slots) do
			if sl.st ~= st then
				local dx, dy = st.x - sl.x, st.y - sl.y
				if math.abs(dx) < S(70) and math.abs(dy) < S(30) then
					local dist = dx * dx + dy * dy * 3
					if not bd or dist < bd then best, bd = sl, dist end
				end
			end
		end
		return best
	end

	local function overPalette()
		local pal = opts and opts.palette
		if not IsValid(pal) then return false end
		local x, y = pal:LocalToScreen(0, 0)
		local mx, my = gui.MousePos()
		return mx >= x and mx <= x + pal:GetWide() and my >= y and my <= y + pal:GetTall()
	end
	ws.OverPalette = overPalette
	function ws:IsDragging() return drag ~= nil end

	local function drop()
		local st = drag.st
		drag, snap = nil, nil
		removeStack(st)
		if overPalette() then
			UI.Sound("click")
			return
		end
		layout()
		local sl = findSnap(st)
		if sl and sl.st == hat and countBlocks(d.actions) + countBlocks(st.list) > MAX_BLOCKS then
			P.Toast(P.L("toast_error"), P.L("cu_full", { V = MAX_BLOCKS }), "warn", 3)
			sl = nil
		end
		if sl then
			for j, a in ipairs(st.list) do table.insert(sl.list, sl.i + j - 1, a) end
			UI.Sound("ok")
		else
			st.floating = nil
			stacks[#stacks + 1] = st
			UI.Sound("toggle")
		end
	end

	local function menu(e)
		local items = {}
		if FIELDS[e.a.t] then items[#items + 1] = { P.L("cu_edit_block"), "pen", function() ws:Edit(e) end } end
		items[#items + 1] = { P.L("cu_duplicate"), "copy", function()
			table.insert(e.list, e.i + 1, table.Copy(e.a))
			UI.Sound("ok")
		end }
		items[#items + 1] = { P.L("cu_detach"), "undo", function()
			local a = table.remove(e.list, e.i)
			if not e.st.hat and #e.st.list == 0 then removeStack(e.st) end
			stacks[#stacks + 1] = { x = e.x + S(40), y = e.y + S(20), list = { a } }
		end }
		items[#items + 1] = false
		items[#items + 1] = { P.L("cu_delete_block"), "trash", function()
			table.remove(e.list, e.i)
			if not e.st.hat and #e.st.list == 0 then removeStack(e.st) end
		end, true }
		if e.i < #e.list then
			items[#items + 1] = { P.L("cu_delete_below"), "trash", function()
				for j = #e.list, e.i, -1 do table.remove(e.list, j) end
				if not e.st.hat and #e.st.list == 0 then removeStack(e.st) end
			end, true }
		end
		UI.Popup(items)
	end

	function ws:Edit(e)
		local keepBody, keepEls = e.a.body, e.a.els
		editBlock(e.a, function(n)
			n.body, n.els = keepBody, keepEls
			e.list[e.i] = n
		end, { vars = varsOf(d.actions), cmds = opts and opts.cmds or {}, self = d.id })
	end

	ws.OnMousePressed = function(s, code)
		local mx, my = s:CursorPos()
		local wx, wy = toWorld(mx, my)
		layout()
		local e = hitEntry(wx, wy)
		if code == MOUSE_RIGHT then
			if e then menu(e) end
			return
		end
		if code ~= MOUSE_LEFT and code ~= MOUSE_MIDDLE then return end
		s:MouseCapture(true)
		if code == MOUSE_LEFT and e then press = { e = e, mx = mx, my = my, wx = wx, wy = wy }
		elseif code == MOUSE_LEFT and hitHat(wx, wy) then press = { hat = true, mx = mx, my = my, wx = wx, wy = wy }
		else press = { pan = true, mx = mx, my = my, px = s.panX, py = s.panY } end
	end
	ws.OnMouseReleased = function(s)
		s:MouseCapture(false)
		local p = press
		press = nil
		if not p or p.moved then return end
		if p.e and FIELDS[p.e.a.t] then ws:Edit(p.e)
		elseif p.hat and opts and opts.onHat then opts.onHat() end
	end
	ws.OnMouseWheeled = function(s, delta)
		local mx, my = s:CursorPos()
		zoomTo(s.zoom * (delta > 0 and 1.12 or 1 / 1.12), mx, my)
		return true
	end
	-- what is held never leaves the workspace: its first block stays whole inside it
	local function keepInside(x, y, bw, bh)
		local w, h = ws:GetSize()
		local x1, y1 = toWorld(S(8), S(16))
		local x2, y2 = toWorld(w - S(8), h - S(30))
		return math.Clamp(x, x1, math.max(x1, x2 - bw)), math.Clamp(y, y1, math.max(y1, y2 - bh))
	end
	-- and the view never goes so far that every block is lost: when none is on the screen, it
	-- stops at the closest one
	local function keepView()
		local w, h = ws:GetSize()
		if w < S(200) or h < S(200) then return end
		local z, mg = ws.zoom, S(60)
		local best, bx, by
		local function try(x, y, bw, bh)
			local x1, y1 = ws.panX + x * z, ws.panY + y * z
			local x2, y2 = x1 + bw * z, y1 + bh * z
			local dx = x2 < mg and mg - x2 or x1 > w - mg and w - mg - x1 or 0
			local dy = y2 < mg and mg - y2 or y1 > h - mg and h - mg - y1 or 0
			local dist = dx * dx + dy * dy
			if not best or dist < best then best, bx, by = dist, dx, dy end
		end
		try(hat.x, hat.y, hat.w or S(320), S(HATH))
		for _, e in ipairs(entries) do
			if best == 0 then return end
			if not (drag and e.st == drag.st) then try(e.x, e.y, e.w, S(BH)) end
		end
		ws.panX, ws.panY = ws.panX + bx, ws.panY + by
	end
	ws.Think = function(s)
		local mx, my = s:CursorPos()
		local wx, wy = toWorld(mx, my)
		if press and not press.moved and math.abs(mx - press.mx) + math.abs(my - press.my) > S(5) then
			press.moved = true
			if press.e then lift(press.e, press.wx, press.wy, input.IsShiftDown())
			elseif press.hat then press.hatDX, press.hatDY = press.wx - hat.x, press.wy - hat.y end
		end
		if press and press.moved then
			if press.pan then s.panX, s.panY = press.px + (mx - press.mx), press.py + (my - press.my)
			elseif press.hat then hat.x, hat.y = keepInside(wx - press.hatDX, wy - press.hatDY, hat.w or S(320), S(HATH)) end
		end
		if drag then
			local first = drag.st.list[1]
			drag.st.x, drag.st.y = keepInside(wx - drag.dx, wy - drag.dy, first and headW(first) or S(170), S(BH))
			-- slots are worked out without the stack that moves
			local keep = drag.st
			removeStack(keep)
			layout()
			stacks[#stacks + 1] = keep
			snap = not overPalette() and findSnap(keep) or nil
			if not input.IsMouseDown(MOUSE_LEFT) then drop() press = nil end
			-- near the edges the view slides, only while the mouse is really over the workspace
			local w, h = s:GetSize()
			local edge, step = S(26), FrameTime() * 400
			if mx >= 0 and my >= 0 and mx <= w and my <= h then
				if mx < edge then s.panX = s.panX + step elseif mx > w - edge then s.panX = s.panX - step end
				if my < edge then s.panY = s.panY + step elseif my > h - edge then s.panY = s.panY - step end
			end
		elseif not press then
			hover = nil
			if s:IsHovered() then
				local e = hitEntry(wx, wy)
				hover = e or (hitHat(wx, wy) and hat) or nil
			end
			s:SetCursor(hover and "hand" or "sizeall")
		end
		keepView()
	end
	function ws:Lit(steps)
		ws.trace = {}
		for i, st in ipairs(steps or {}) do
			if isstring(st.p) then ws.trace[st.p] = { r = st.r == true, x = st.x, at = RealTime() + (i - 1) * 0.09 } end
		end
	end
	center()
	return ws
end

-- ------------------------------------------------------------------ ready-made commands

local function T(id, icon, col, def, trigger, args, actions, extra)
	local d = { id = id, icon = icon, col = col, def = def, trigger = trigger, args = args or {}, actions = actions, help = "" }
	for k, v in pairs(extra or {}) do d[k] = v end
	return d
end
local TEMPLATES = {
	T("kit", "gun", { r = 52, g = 172, b = 98 }, "vip", { k = "cmd" }, { { type = "player", hint = "jogador", optional = true } }, {
		{ t = "if", cond = { k = "alive" }, body = {
			{ t = "give", class = "weapon_ar2" }, { t = "give", class = "weapon_shotgun" }, { t = "armor", n = 100 },
			{ t = "effect", fx = "magic" }, { t = "toast", text = "Kit recebido de {caller}!" },
		}, els = { { t = "msg_caller", text = "{target} está morto.", c = { r = 255, g = 130, b = 144 } } } },
	}, { cooldown = 300 }),
	T("cura", "heart", { r = 255, g = 84, b = 104 }, "user", { k = "cmd" }, {}, {
		{ t = "heal", n = 50 }, { t = "effect", fx = "magic" }, { t = "sound", path = "items/smallmedkit1.wav" }, { t = "toast", text = "Você recebeu 50 de vida. Agora tem {hp}." },
	}, { cooldown = 120, alive = true }),
	T("bemvindo", "door", { r = 76, g = 132, b = 255 }, "user", { k = "join" }, {}, {
		{ t = "center", text = "Bem-vindo, {target}!" }, { t = "msg_all", text = "{target} entrou. Agora somos {players}!", c = { r = 120, g = 190, b = 255 } }, { t = "sound_all", path = "buttons/bell1.wav" },
	}),
	T("aviso", "megaphone", { r = 236, g = 118, b = 40 }, "user", { k = "timer", n = 10 }, {}, {
		{ t = "msg_all", text = "Leia as regras com !rules e chame a staff com !report.", c = { r = 255, g = 196, b = 74 } },
	}),
	T("sorteio", "gift", { r = 226, g = 92, b = 168 }, "admin", { k = "cmd" }, {}, {
		{ t = "announce", text = "Sorteio em 3 segundos..." }, { t = "wait", n = 3 },
		{ t = "targets", who = "random", n = 1, body = { { t = "announce", text = "{target} ganhou o sorteio!" }, { t = "effect", fx = "pop" }, { t = "give", class = "weapon_rpg" } } },
	}),
	T("roleta", "target", { r = 214, g = 64, b = 82 }, "user", { k = "cmd" }, {}, {
		{ t = "center", text = "Girando..." }, { t = "wait", n = 2 },
		{ t = "if", cond = { k = "chance", n = 50 }, body = { { t = "slay" }, { t = "msg_all", text = "{caller} perdeu na roleta!", c = { r = 255, g = 130, b = 144 } } },
			els = { { t = "msg_all", text = "{caller} sobreviveu à roleta!", c = { r = 84, g = 220, b = 138 } }, { t = "armor", n = 50 } } },
	}, { cooldown = 60, alive = true }),
	T("dado", "box", { r = 240, g = 96, b = 56 }, "user", { k = "cmd" }, {}, {
		{ t = "var_set", var = "n", text = "{rand:1-6}" }, { t = "msg_all", text = "{caller} jogou o dado e tirou {n}!" },
		{ t = "if", cond = { k = "compare", a = "{n}", op = "eq", b = "6" }, body = { { t = "effect", fx = "pop" }, { t = "toast", text = "Seis! Sorte grande." } } },
	}, { cooldown = 10 }),
	T("evento", "flag", { r = 28, g = 164, b = 186 }, "admin", { k = "cmd" }, {}, {
		{ t = "announce", text = "Evento começando! Todos serão levados até {caller}." }, { t = "wait", n = 5 },
		{ t = "targets", who = "others", body = { { t = "bring" }, { t = "freeze", on = true } } },
		{ t = "center", text = "Valendo em 3..." }, { t = "wait", n = 3 },
		{ t = "targets", who = "others", body = { { t = "freeze", on = false }, { t = "flash", c = { r = 255, g = 255, b = 255 }, n = 1 } } },
	}),
	T("ajuda", "info", { r = 132, g = 96, b = 220 }, "user", { k = "chat", word = "ajuda" }, {}, {
		{ t = "toast", text = "Precisa de ajuda? Digite !report para chamar a staff." },
	}, { cooldown = 60 }),
}

-- ------------------------------------------------------------------ the page of rules

local function rulesPage(page, d)
	local sc = UI.Scroll(page)
	sc:Dock(FILL)
	UI.Section(sc, P.L("cu_who"), P.L("cu_who_d"))
	local ladder = vgui.Create("DPanel", sc)
	ladder:Dock(TOP)
	ladder.Paint = nil
	local ranks = P.SortedRanks()
	table.sort(ranks, function(a, b) return (a.immunity or 0) < (b.immunity or 0) end)
	local btns = {}
	for _, r in ipairs(ranks) do
		local b = vgui.Create("DButton", ladder)
		b:SetText("")
		local disp = r.display or r.name
		surface.SetFont("Praetor.SmallB")
		b:SetSize(surface.GetTextSize(disp) + S(52), S(36))
		local style = UI.RankStyle(r)
		local rc = style and style.c1 and Color(style.c1.r, style.c1.g, style.c1.b) or C.muted
		local mine = P.CanManageRank(LocalPlayer(), r.name) or r.name == "user"
		UI.Tip(b, P.L("cu_from", { S = disp }))
		b.Paint = function(s2, w, h)
			local on = d.def == "user" or P.Inherits(r.name, d.def)
			local first = d.def == r.name
			s2.hov = UI.Lerp(s2.hov or 0, s2:IsHovered() and 1 or 0, 14)
			UI.Round(0, 0, w, h, h / 2, on and Color(C.laurel.r, C.laurel.g, C.laurel.b, first and 80 or 36) or P.LerpColor(s2.hov, C.panel2, C.hover), first and C.laurel or (on and Color(C.laurel.r, C.laurel.g, C.laurel.b, 110) or C.line))
			UI.Icon(on and "check" or "cross", S(10), (h - 16) / 2, 16, Color(255, 255, 255, on and 255 or 90))
			UI.Round(S(32), h / 2 - S(4), S(8), S(8), S(4), rc)
			UI.Text(disp, "Praetor.SmallB", S(46), h / 2, on and C.ivory or C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		b.DoClick = function()
			if not mine then P.Toast(P.L("toast_error"), P.L("err_rank_authority"), "warn", 3) return end
			UI.Sound("click")
			d.def = r.name
		end
		btns[#btns + 1] = b
	end
	ladder.PerformLayout = function(s, w)
		local x, y = 0, 0
		for _, b in ipairs(btns) do
			if x + b:GetWide() > w and x > 0 then x, y = 0, y + S(42) end
			b:SetPos(x, y)
			x = x + b:GetWide() + S(6)
		end
		local th = y + S(36)
		if s:GetTall() ~= th then s:SetTall(th) end
	end

	UI.Section(sc, P.L("cu_rules"), P.L("cu_rules_d"))
	local function numRow(key, val, set)
		local row = vgui.Create("DPanel", sc)
		row:Dock(TOP)
		row:SetTall(S(52))
		row:DockMargin(0, 0, 0, S(4))
		row.Paint = function(_, w, h)
			UI.Text(P.L("cu_" .. key), "Praetor.BodyB", 0, S(14), C.ivory)
			UI.Text(UI.Fit(P.L("cud_" .. key), "Praetor.Tiny", w - S(200)), "Praetor.Tiny", 0, S(34), C.dim)
		end
		local e = UI.Entry(row, "0", tostring(val or 0))
		e:SetNumeric(true)
		e:Dock(RIGHT)
		e:SetWide(S(170))
		e:DockMargin(0, S(8), 0, S(8))
		e.OnChange = function(s2) set(tonumber(s2:GetValue()) or 0) end
	end
	numRow("cooldown", d.cooldown, function(v) d.cooldown = v end)
	numRow("gcooldown", d.gcooldown, function(v) d.gcooldown = v end)
	if P.IsDarkRP() then numRow("cost", d.cost, function(v) d.cost = v end) end
	local sw1 = UI.Switch(sc, P.L("cu_alive"), P.L("cud_alive"), d.alive == true, function(v) d.alive = v end)
	sw1:Dock(TOP)
	local sw2 = UI.Switch(sc, P.L("cu_silent"), P.L("cu_silent_d"), d.silent == true, function(v) d.silent = v end)
	sw2:Dock(TOP)
	local arow = vgui.Create("DPanel", sc)
	arow:Dock(TOP)
	arow:SetTall(S(52))
	arow.Paint = function(_, w)
		UI.Text(P.L("cu_aliases"), "Praetor.BodyB", 0, S(14), C.ivory)
		UI.Text(UI.Fit(P.L("cud_aliases"), "Praetor.Tiny", w - S(260)), "Praetor.Tiny", 0, S(34), C.dim)
	end
	local ae = UI.Entry(arow, "kits, k", table.concat(d.aliases or {}, ", "))
	ae:Dock(RIGHT)
	ae:SetWide(S(240))
	ae:DockMargin(0, S(8), 0, S(8))
	ae.OnChange = function(s2)
		local out = {}
		for a in s2:GetValue():gmatch("[^,%s]+") do out[#out + 1] = a:lower() end
		d.aliases = out
	end
	local crow = vgui.Create("DPanel", sc)
	crow:Dock(TOP)
	crow:SetTall(S(52))
	crow.Paint = function(_, w)
		UI.Text(P.L("cu_color"), "Praetor.BodyB", 0, S(14), C.ivory)
		UI.Text(UI.Fit(P.L("cud_color"), "Praetor.Tiny", w - S(120)), "Praetor.Tiny", 0, S(34), C.dim)
	end
	local sw = UI.Swatch(crow, P.ReadColor(d.col, C.bronze), function(c) d.col = { r = c.r, g = c.g, b = c.b } end)
	sw:Dock(RIGHT)
	sw:SetWide(S(80))
	sw:DockMargin(0, S(8), 0, S(8))
	return sc
end

-- ------------------------------------------------------------------ editor

local cmdsCache = {}

local function editor(right, src, onSaved)
	right:Clear()
	local d = table.Copy(src or { id = "", help = "", def = "admin", icon = "wrench", args = {}, actions = {}, silent = false, trigger = { k = "cmd" } })
	d.args, d.actions, d.icon = d.args or {}, d.actions or {}, d.icon or "wrench"
	d.trigger = d.trigger or { k = "cmd" }
	local was = src and src.saved and src.id or nil
	local E = {}

	-- ---------------------------------------------------------- top: icon, name, what it does, buttons
	local top = vgui.Create("DPanel", right)
	top:Dock(TOP)
	top:SetTall(S(64))
	top:DockMargin(0, 0, 0, S(8))
	top.Paint = function(_, w, h) UI.Round(0, 0, w, h, S(12), C.panel, C.line) end
	top:DockPadding(S(10), S(10), S(10), S(10))
	local iconBtn = vgui.Create("DButton", top)
	iconBtn:SetText("")
	iconBtn:Dock(LEFT)
	iconBtn:SetWide(S(44))
	UI.Tip(iconBtn, P.L("cu_icon"))
	iconBtn.Paint = function(s2, w, h)
		local col = d.col and P.ReadColor(d.col, C.bronze) or C.bronze
		UI.Round(0, 0, w, h, S(10), s2:IsHovered() and P.LerpColor(0.2, col, color_white) or col, shade(col, 0.55))
		UI.Icon(d.icon, (w - 32) / 2, (h - 32) / 2, 32)
	end
	iconBtn.DoClick = function() UI.PickIcon(d.icon, function(n) d.icon = n end) end
	local nameBox, name = UI.IconEntry(top, P.L("cu_name_ph"), d.id, "!")
	nameBox.noClear = true
	nameBox:Dock(LEFT)
	nameBox:SetWide(S(170))
	nameBox:DockMargin(S(8), S(1), 0, S(1))
	UI.Tip(name, P.L("cu_id"))
	name.OnChange = function(s2)
		local v = s2:GetValue():lower():gsub("[^%w_]", "")
		if v ~= s2:GetValue() then s2:SetValue(v) s2:SetCaretPos(#v) end
		d.id = v
	end
	local function save()
		if countBlocks(d.actions) == 0 then P.Toast(P.L("toast_error"), P.L("err_cmd_empty"), "warn", 4) return end
		if IsValid(E.ws) then E.ws:Save() end
		P.Request("custom_save", { d = d, was = was })
		E.pendingSave = d.id
	end
	local saveB = UI.Button(top, P.L("ui_save"), "primary", "check", save)
	saveB:Dock(RIGHT)
	saveB:SetWide(S(116))
	local testB = UI.Button(top, P.L("cu_try"), "ghost", "bolt", function()
		if countBlocks(d.actions) == 0 then P.Toast(P.L("toast_error"), P.L("err_cmd_empty"), "warn", 4) return end
		if IsValid(E.ws) then E.ws:Save() end
		local copy = table.Copy(d)
		if copy.id == "" then copy.id = "teste" end
		P.Request("custom_test", { d = copy })
		UI.Sound("click")
	end)
	testB:Dock(RIGHT)
	testB:SetWide(S(104))
	testB:DockMargin(S(6), 0, S(6), 0)
	UI.Tip(testB, P.L("cu_try_d"))
	local more = UI.Button(top, "", "ghost", "rows", function()
		local items = {
			{ P.L("cu_duplicate_cmd"), "copy", function()
				local c = table.Copy(d)
				c.id, c.saved = (d.id ~= "" and d.id .. "2" or ""), nil
				editor(right, c, onSaved)
			end },
		}
		if was then
			items[#items + 1] = false
			items[#items + 1] = { P.L("ui_delete"), "trash", function()
				UI.Confirm(P.L("ui_delete"), P.L("cu_delete_q", { S = was }), function()
					P.Request("custom_delete", { id = was })
					editor(right, nil, onSaved)
				end, true)
			end, true }
		end
		UI.Popup(items)
	end)
	more:Dock(RIGHT)
	more:SetWide(S(40))
	local help = UI.Entry(top, P.L("cu_help"), d.help or "")
	help:Dock(FILL)
	help:DockMargin(S(8), S(1), 0, S(1))
	help.OnChange = function(s2) d.help = s2:GetValue() end

	-- ---------------------------------------------------------- the two pages
	local tabs = vgui.Create("DPanel", right)
	tabs:Dock(TOP)
	tabs:SetTall(S(34))
	tabs:DockMargin(0, 0, 0, S(8))
	tabs.Paint = nil
	local body = vgui.Create("DPanel", right)
	body:Dock(FILL)
	body.Paint = nil
	local page = "blocks"
	local showPage
	for i, id in ipairs({ "blocks", "rules" }) do
		local b = vgui.Create("DButton", tabs)
		b:SetText("")
		b:Dock(LEFT)
		b:SetWide(S(150))
		b:DockMargin(0, 0, S(6), 0)
		b.Paint = function(s2, w, h)
			local on = page == id
			s2.hov = UI.Lerp(s2.hov or 0, s2:IsHovered() and 1 or 0, 14)
			UI.Round(0, 0, w, h, h / 2, on and C.bronze or P.LerpColor(s2.hov, C.panel2, C.hover), on and C.ink or C.line)
			UI.Icon(i == 1 and "grid" or "gear", S(14), (h - 16) / 2, 16)
			UI.Text(P.L("cu_page_" .. id), "Praetor.SmallB", S(38), h / 2, on and color_white or C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		b.DoClick = function() if page ~= id then UI.Sound("tab") page = id showPage() end end
	end
	-- a short line about the trigger, on the right of the tabs
	tabs.PaintOver = function(_, w, h)
		local l1, l2 = triggerText(d)
		local t = UI.Fit(l1 .. (l2 and (" " .. l2) or ""), "Praetor.Small", w - S(340))
		surface.SetFont("Praetor.Small")
		UI.Icon(TRIGGER_ICON[d.trigger.k] or "bolt", w - surface.GetTextSize(t) - S(22), (h - 16) / 2, 16)
		UI.Text(t, "Praetor.Small", w, h / 2, C.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	showPage = function()
		if IsValid(E.ws) then E.ws:Save() end
		body:Clear()
		if page == "rules" then rulesPage(body, d) return end
		-- palette on the left
		local pal = vgui.Create("DPanel", body)
		pal:Dock(LEFT)
		pal:SetWide(S(214))
		pal:DockMargin(0, 0, S(8), 0)
		pal.Paint = function(_, w, h)
			local trash = IsValid(E.ws) and E.dragging and E.ws.OverPalette()
			UI.Round(0, 0, w, h, S(12), trash and Color(C.crimson.r, C.crimson.g, C.crimson.b, 40) or C.panel, trash and C.crimson or C.line)
		end
		pal.PaintOver = function(_, w, h)
			if E.dragging then
				UI.Round(S(8), h / 2 - S(34), w - S(16), S(68), S(10), Color(20, 10, 12, 235), C.crimson)
				UI.Icon("trash", w / 2 - 16, h / 2 - S(26), 32)
				UI.Text(P.L("cu_trash"), "Praetor.Tiny", w / 2, h / 2 + S(18), C.crimsonL, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
		pal:DockPadding(S(8), S(8), S(4), S(8))
		local sBox, sEntry = UI.IconEntry(pal, P.L("cu_find_block"), "", "search")
		sBox:Dock(TOP)
		sBox:SetTall(S(32))
		sBox:DockMargin(0, 0, S(4), S(6))
		local psc = UI.Scroll(pal, C.panel)
		psc:Dock(FILL)
		local owner = P.IsOwner(LocalPlayer())
		local closed = E.closed or {}
		E.closed = closed
		local function fillPalette()
			psc:Clear()
			local q = P.Trim(sEntry:GetValue()):lower()
			for _, cat in ipairs(CATS) do
				if not cat.darkrp or P.IsDarkRP() then
					local items = {}
					for _, t in ipairs(cat.blocks) do
						local label = P.L("blk_" .. t)
						if (t ~= "console" or owner) and (q == "" or label:lower():find(q, 1, true)) then items[#items + 1] = { t, label } end
					end
					if #items > 0 then
						local hd = vgui.Create("DButton", psc)
						hd:SetText("")
						hd:Dock(TOP)
						hd:SetTall(S(26))
						hd:DockMargin(0, S(4), S(4), S(2))
						local title = P.Upper(P.L("cu_cat_" .. cat.id))
						local isClosed = closed[cat.id] and q == ""
						hd.Paint = function(s2, w, h)
							UI.Round(0, h / 2 - S(6), S(12), S(12), S(4), cat.col)
							UI.Text(title, "Praetor.Tiny", S(18), h / 2, s2:IsHovered() and C.ivory or C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
							UI.Icon("chevdown", w - S(20), (h - 16) / 2, 16, Color(255, 255, 255, 120))
						end
						hd.DoClick = function() closed[cat.id] = not closed[cat.id] UI.Sound("click") fillPalette() end
						if not isClosed then
							for _, it in ipairs(items) do
								local t = it[1]
								local b = vgui.Create("DButton", psc)
								b:SetText("")
								b:Dock(TOP)
								b:SetTall(S(32))
								b:DockMargin(0, 0, S(4), S(4))
								UI.Tip(b, P.L("blkd_" .. t, nil, P.L("cu_palette_hint")))
								b.blockType = t
								b.Paint = function(s2, w, h)
									s2.hov = UI.Lerp(s2.hov or 0, s2:IsHovered() and 1 or 0, 16)
									local col = P.LerpColor(s2.hov * 0.15, cat.col, color_white)
									UI.Round(0, 0, w, h, S(8), shade(col, 0.55))
									UI.Round(1, 1, w - 2, h - 3, S(7), col)
									UI.Round(S(4), S(4), h - S(9), h - S(9), S(6), shade(col, 0.7))
									UI.Icon(ICON[t] or "bolt", S(4) + (h - S(9) - 16) / 2, (h - 16) / 2 - 1, 16)
									UI.Text(UI.Fit(it[2], "Praetor.SmallB", w - h - S(8)), "Praetor.SmallB", h + S(2), h / 2 - 1, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
								end
								b.OnMousePressed = function(_, code)
									if code == MOUSE_LEFT then E.press = { t = t, x = gui.MouseX(), y = gui.MouseY() } end
								end
							end
						end
					end
				end
			end
		end
		sEntry.OnChange = function() fillPalette() end
		fillPalette()
		-- the workspace
		local ws = newWorkspace(body, d, {
			palette = pal, cmds = cmdsCache,
			onWide = function() if right.ToggleWide then right.ToggleWide() end end,
			onHat = function() editTrigger(d, function(tr, args) d.trigger, d.args = tr, args end) end,
		})
		ws:Dock(FILL)
		E.ws = ws
	end
	showPage()

	-- a block from the palette: a click puts it at the end, dragging takes it to the workspace
	right.Think = function()
		E.dragging = IsValid(E.ws) and E.ws:IsDragging()
		if E.press then
			if not input.IsMouseDown(MOUSE_LEFT) then
				if IsValid(E.ws) then E.ws:Append(E.press.t) end
				E.press = nil
			elseif math.abs(gui.MouseX() - E.press.x) + math.abs(gui.MouseY() - E.press.y) > S(6) then
				if IsValid(E.ws) then E.ws:StartNew(E.press.t) end
				E.press = nil
			end
		end
	end

	P.On("custom_saved", function(r)
		if not IsValid(right) or not E.pendingSave or r.id ~= E.pendingSave then return end
		E.pendingSave = nil
		if onSaved then onSaved(r.id) end
		local keep = table.Copy(d)
		keep.id, keep.saved = r.id, true
		timer.Simple(0, function() if IsValid(right) then editor(right, keep, onSaved) end end)
	end)
	P.On("custom_trace", function(r)
		if IsValid(E.ws) then
			if page ~= "blocks" then page = "blocks" showPage() end
			E.ws:Lit(r.steps)
			local n, bad = 0, 0
			for _, st in ipairs(r.steps or {}) do n = n + 1 if not st.r then bad = bad + 1 end end
			P.Toast(P.L("cu_try"), P.L("cu_test_done", { V = n, V2 = bad }), bad > 0 and "warn" or "ok", 5)
		end
	end)
end

-- ------------------------------------------------------------------ the gallery of ready-made commands

local function gallery(onPick)
	local m = UI.Modal(P.L("cu_templates"), S(760), S(560))
	local intro = UI.Label(m.body, P.L("cu_templates_d"), "Praetor.Small", C.muted)
	intro:Dock(TOP)
	intro:DockMargin(0, 0, 0, S(8))
	local sc = UI.Scroll(m.body, C.panel)
	sc:Dock(FILL)
	local grid = vgui.Create("DPanel", sc)
	grid:Dock(TOP)
	grid.Paint = nil
	local cards = {}
	for _, t in ipairs(TEMPLATES) do
		local b = vgui.Create("DButton", grid)
		b:SetText("")
		local col = P.ReadColor(t.col, C.bronze)
		local l1, l2 = triggerText(t)
		b.Paint = function(s2, w, h)
			s2.hov = UI.Lerp(s2.hov or 0, s2:IsHovered() and 1 or 0, 14)
			UI.Round(0, 0, w, h, S(12), P.LerpColor(s2.hov, C.panel2, C.hover), P.LerpColor(s2.hov, C.line, col))
			UI.Round(S(10), S(10), S(44), S(44), S(10), col, shade(col, 0.55))
			UI.Icon(t.icon, S(10) + 6, S(10) + 6, 32)
			UI.Text(UI.Fit(P.L("tpl_" .. t.id), "Praetor.BodyB", w - S(74)), "Praetor.BodyB", S(64), S(20), C.ivory, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			UI.Text(UI.Fit(l1 .. (l2 and (" " .. l2) or ""), "Praetor.Tiny", w - S(74)), "Praetor.Tiny", S(64), S(42), col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			local lines = UI.Wrap(P.L("tpld_" .. t.id), "Praetor.Small", w - S(20))
			for i = 1, math.min(3, #lines) do UI.Text(lines[i], "Praetor.Small", S(10), S(66) + (i - 1) * S(18), C.muted) end
			UI.Text(P.L("cu_n_blocks", { V = countBlocks(t.actions) }), "Praetor.Tiny", w - S(10), h - S(14), C.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		b.DoClick = function()
			UI.Sound("ok")
			m:Close()
			local c = table.Copy(t)
			c.help = P.L("tpld_" .. t.id)
			onPick(c)
		end
		cards[#cards + 1] = b
	end
	grid.PerformLayout = function(s, w)
		local cols, gap = 3, S(8)
		local cw = math.floor((w - gap * (cols - 1)) / cols)
		local ch = S(146)
		for i, b in ipairs(cards) do
			b:SetPos(((i - 1) % cols) * (cw + gap), math.floor((i - 1) / cols) * (ch + gap))
			b:SetSize(cw, ch)
		end
		local th = math.ceil(#cards / cols) * (ch + gap)
		if s:GetTall() ~= th then s:SetTall(th) end
	end
end

-- ------------------------------------------------------------------ tab

P.AddTab("custom", {
	cat = "server", icon = "wrench", order = 1,
	can = function() return P.MyHas("manage_commands") end,
	build = function(panel)
		local left = vgui.Create("DPanel", panel)
		left:Dock(LEFT)
		left:SetWide(S(240))
		left:DockMargin(0, 0, S(10), 0)
		left.Paint = nil
		local right = vgui.Create("DPanel", panel)
		right:Dock(FILL)
		right.Paint = nil
		local selected
		local function onSaved(id) selected = id end
		-- more room for the blocks: the list of commands hides
		local function wide() left:SetVisible(not P.CustomWide) panel:InvalidateLayout(true) end
		right.ToggleWide = function() P.CustomWide = not P.CustomWide UI.Sound("toggle") wide() end
		wide()
		local btnRow = vgui.Create("DPanel", left)
		btnRow:Dock(TOP)
		btnRow:SetTall(S(38))
		btnRow:DockMargin(0, 0, 0, S(8))
		btnRow.Paint = nil
		local new = UI.Button(btnRow, P.L("cu_new"), "primary", "wrench", function() selected = nil editor(right, nil, onSaved) end)
		local tpl = UI.Button(btnRow, P.L("cu_templates_b"), "ghost", "gift", function() gallery(function(c) selected = nil editor(right, c, onSaved) end) end)
		btnRow.PerformLayout = function(_, w, h)
			local half = math.floor((w - S(6)) / 2)
			new:SetPos(0, 0) new:SetSize(half, h)
			tpl:SetPos(half + S(6), 0) tpl:SetSize(w - half - S(6), h)
		end
		local sBox, sEntry = UI.IconEntry(left, P.L("cu_find"), "", "search")
		sBox:Dock(TOP)
		sBox:SetTall(S(32))
		sBox:DockMargin(0, 0, 0, S(8))
		local api = UI.Label(left, P.L("cu_api"), "Praetor.Tiny", C.dim)
		api:SetWrap(true)
		api:SetAutoStretchVertical(true)
		api:Dock(BOTTOM)
		api:DockMargin(0, S(6), 0, 0)
		local list = UI.Scroll(left)
		list:Dock(FILL)
		editor(right, nil, onSaved)
		local data = {}

		local function fill()
			if not IsValid(list) then return end
			list:Clear()
			local q = P.Trim(sEntry:GetValue()):lower()
			local shown = 0
			for _, c in ipairs(data) do
				if q == "" or c.id:find(q, 1, true) or (c.help or ""):lower():find(q, 1, true) then
					shown = shown + 1
					local b = vgui.Create("DButton", list)
					b:SetText("")
					b:Dock(TOP)
					b:SetTall(S(62))
					b:DockMargin(0, 0, S(4), S(6))
					local n = countBlocks(c.actions)
					local col = P.ReadColor(c.col, C.bronze)
					local l1, l2 = triggerText(c)
					local tk = (c.trigger or {}).k or "cmd"
					local sw = vgui.Create("DButton", b)
					sw:SetText("")
					UI.Tip(sw, P.L("cu_onoff"))
					sw:SetSize(S(34), S(20))
					b.PerformLayout = function(_, w) sw:SetPos(w - S(44), S(10)) end
					sw.Paint = function(_, w, h)
						local on = c.enabled ~= false
						UI.Round(0, 0, w, h, h / 2, on and C.laurel or C.bg, C.ink)
						UI.Round(on and w - h + S(3) or S(3), S(3), h - S(6), h - S(6), (h - S(6)) / 2, color_white)
					end
					sw.DoClick = function()
						UI.Sound("toggle")
						c.enabled = c.enabled == false
						P.Request("custom_toggle", { id = c.id, on = c.enabled })
					end
					b.Paint = function(s2, w, h)
						s2.hov = UI.Lerp(s2.hov or 0, s2:IsHovered() and 1 or 0, 14)
						local sel = selected == c.id
						local off = c.enabled == false
						UI.Round(0, 0, w, h, S(10), sel and Color(C.bronze.r, C.bronze.g, C.bronze.b, 40) or P.LerpColor(s2.hov, C.panel2, C.hover), sel and C.bronze or C.line)
						local box = h - S(16)
						UI.Round(S(8), S(8), box, box, S(10), off and C.panel3 or col, off and C.line or shade(col, 0.55))
						UI.Icon(c.icon or "wrench", S(8) + (box - 32) / 2, S(8) + (box - 32) / 2, 32, Color(255, 255, 255, off and 110 or 255))
						local x = S(8) + box + S(10)
						local title = tk == "cmd" and ("!" .. c.id) or c.id
						UI.Text(UI.Fit(title, "Praetor.BodyB", w - x - S(52)), "Praetor.BodyB", x, S(18), off and C.dim or C.ivory, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
						UI.Icon(TRIGGER_ICON[tk] or "bolt", x, S(32), 16, Color(255, 255, 255, 150))
						UI.Text(UI.Fit(tk == "cmd" and P.L("cu_from", { S = rankName(c.def) }) or (l1 .. (l2 and (" " .. l2) or "")), "Praetor.Tiny", w - x - S(28)), "Praetor.Tiny", x + S(20), S(40), C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
						UI.Text(P.L("cu_n_blocks", { V = n }), "Praetor.Tiny", w - S(10), h - S(12), C.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					end
					b.DoClick = function()
						UI.Sound("click")
						selected = c.id
						local copy = table.Copy(c)
						copy.saved = true
						editor(right, copy, onSaved)
					end
				end
			end
			if shown == 0 then
				local e = vgui.Create("DPanel", list)
				e:Dock(TOP)
				e:SetTall(S(120))
				e.Paint = function(_, w, h)
					UI.Round(0, 0, w, h, S(10), C.panel, C.line)
					UI.Icon("wrench", w / 2 - 16, S(16), 32, Color(255, 255, 255, 90))
					UI.Text(P.L(#data == 0 and "cu_none" or "cu_none_found"), "Praetor.SmallB", w / 2, S(64), C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					UI.Text(UI.Fit(P.L("cu_none_hint"), "Praetor.Tiny", w - S(16)), "Praetor.Tiny", w / 2, S(86), C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				end
			end
		end
		sEntry.OnChange = function() fill() end
		P.On("custom_list", function(d)
			data = istable(d.list) and d.list or {}
			table.sort(data, function(a, b) return a.id < b.id end)
			cmdsCache = {}
			for _, c in ipairs(data) do cmdsCache[#cmdsCache + 1] = c.id end
			fill()
		end)
		P.Request("custom_list")
	end,
})
