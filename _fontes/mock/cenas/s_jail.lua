loadstring(PYREAD("../_fontes/mock/base.lua"))()
local me, P = LocalPlayer(), Praetor
local function case(name, end_, len, by, sid, why)
	me.nw.pr_jailed, me.nw.pr_jailend, me.nw.pr_jaillen, me.nw.pr_jailby, me.nw.pr_jailbysid, me.nw.pr_jailr = true, end_, len, by, sid, why
	Shot(name, "JailHUD")
end
case("jail1", NOW + 754, 1800, "Fulano da Silva Sauro Pereira Neto", PLAYERS[2].sid, "RDM")
case("jail2", NOW + 3725, 7200, "Praetor", "", "Matou três jogadores no spawn sem nenhum motivo, depois ficou xingando no chat de voz e tentou derrubar o servidor com props demais")
case("jail3", 0, 0, "Console", "", ("a"):rep(120))
local old = Shot
PY:new() PY:state(500, 700, 0, 0, SCRW, SCRH, 1, "SIGN", 1920, 1080)
me.nw.pr_jailend = NOW + 200
for i, why in ipairs({ "RDM", "Matou três jogadores no spawn sem nenhum motivo, depois ficou xingando no chat de voz e tentou derrubar" }) do
	me.nw.pr_jailr = why
	PY:state(i == 1 and 450 or 1350, 700, 0, 0, SCRW, SCRH, 1, "SIGN", 9999, 9999)
	P.DrawJailSign(i == 1 and me or PLAYERS[2], P.JailInfo(me))
end
PY:save("sign")
