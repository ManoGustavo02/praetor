from lupa.luajit21 import LuaRuntime
import io
R="D:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/addons/praetor/"
L=LuaRuntime(unpack_returned_tuples=True)
L.globals().SRC=io.open(R+"praetor/lua/praetor/sv_jailspot.lua",encoding="utf-8").read()
L.execute(r'''
local VM={} VM.__index=VM function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},VM) end
VM.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end VM.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end VM.__mul=function(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
function Angle(p,y) return {Forward=function() return Vector(math.cos(math.rad(y)),math.sin(math.rad(y)),0) end} end
MASK_PLAYERSOLID_BRUSHONLY,MASK_PLAYERSOLID,CONTENTS_WATER=1,2,32 COLLISION_GROUP_DEBRIS,COLLISION_GROUP_WORLD,COLLISION_GROUP_WEAPON=1,2,3
bit=require("bit") function IsValid(v) return v~=nil end ents={FindByClass=function(c) return c=="info_player_start" and SPAWN and {{GetPos=function() return SPAWN end}} or {} end} TR=0
local function sweep(s,e,mn,mx) TR=TR+1 -- varre uma caixa contra o mundo (caixas solidas)
 local best,hit,ss=1,nil,false local d=e-s
 for _,b in ipairs(WORLD) do local t0,t1,ax,sg=-1e9,1e9,nil,0 local ok=true
  for i,k in ipairs({"x","y","z"}) do local lo,hi=b[i]-mx[k],b[i+3]-mn[k] if math.abs(d[k])<1e-9 then if s[k]<=lo or s[k]>=hi then ok=false end else local a,c=(lo-s[k])/d[k],(hi-s[k])/d[k] local n=-1 if a>c then a,c=c,a n=1 end if a>t0 then t0,ax,sg=a,k,n end t1=math.min(t1,c) end end
  if ok and t0<t1 and t1>0 then if t0<0 then ss=true best=0 hit=b elseif t0<best then best=t0 hit={ax,sg} end end end
 local n=Vector() if hit and hit[2] and type(hit[1])=="string" then n[hit[1]]=hit[2] end
 return {Hit=hit~=nil,StartSolid=ss,Fraction=best,HitPos=s+d*best,HitNormal=n,HitSky=false,HitNoDraw=false} end
local Z=Vector() util={TraceLine=function(t) return sweep(t.start,t.endpos,Z,Z) end,TraceHull=function(t) return sweep(t.start,t.endpos,t.mins,t.maxs) end,PointContents=function(p) for _,w in ipairs(WATER or {}) do if p.x>w[1] and p.x<w[4] and p.y>w[2] and p.y<w[5] and p.z>w[3] and p.z<w[6] then return 32 end end return 0 end,
 IsInWorld=function(p) if math.abs(p.x)>3900 or math.abs(p.y)>3900 or p.z>2900 or p.z<-900 then return false end for _,b in ipairs(WORLD) do if p.x>b[1] and p.x<b[4] and p.y>b[2] and p.y<b[5] and p.z>b[3] and p.z<b[6] then return false end end return true end}
Praetor={JailGround=function(p) return p end} assert(loadstring(SRC))()
local F={-4000,-4000,-1000,4000,4000,0}
local function room(x,y,w,d,h,t) t=t or 10 return {x-w/2-t,y-d/2-t,0,x-w/2,y+d/2+t,h},{x+w/2,y-d/2-t,0,x+w/2+t,y+d/2+t,h},{x-w/2,y-d/2-t,0,x+w/2,y-d/2,h},{x-w/2,y+d/2,0,x+w/2,y+d/2+t,h},{x-w/2-t,y-d/2-t,h,x+w/2+t,y+d/2+t,h+t} end
local function T(name,world,pos) WORLD=world TR=0 local c=os.clock() local p,y,k=Praetor.FindJailSpot(pos) local half,ok=66*k,true
 local tr=sweep(p+Vector(0,0,4),p+Vector(0,0,4),Vector(-half,-half,0),Vector(half,half,115*k)) ok=not tr.StartSolid
 print(string.format("%-34s -> (%5.0f %5.0f %5.0f) tamanho %.1f yaw %3d  dist %4.0f  %s  %d traces %.1fms",name,p.x,p.y,p.z,k,y,math.sqrt((p.x-pos.x)^2+(p.y-pos.y)^2),ok and "LIVRE" or "!!! BATE",TR,(os.clock()-c)*1000)) end
T("campo aberto",{F},Vector(0,0,0)) T("dentro do chao",{F},Vector(100,50,-60)) T("no ar (1500)",{F},Vector(0,0,1500)) T("dentro de um muro grosso",{F,{-100,-600,0,100,600,400}},Vector(0,0,0)) T("encostado na parede",{F,{20,-600,0,40,600,400}},Vector(0,0,0))
T("sala 160x160x130",{F,room(0,0,160,160,130)},Vector(50,50,0)) T("sala 120x120x110 (so pequena)",{F,room(0,0,120,120,110)},Vector(20,0,0)) T("armario 60x60 (nao cabe)",{F,room(0,0,60,60,90)},Vector(0,0,0)) T("teto baixo 100",{F,{-3000,-3000,100,3000,3000,120}},Vector(0,0,0)) T("degrau de 30",{F,{30,-900,0,900,900,30}},Vector(0,0,0)) T("beira de 300",{F,{-900,-900,0,30,900,300}},Vector(0,0,300))
WATER={{-500,-500,0,500,500,200}} T("na agua",{F},Vector(0,0,0)) WATER=nil SPAWN=Vector(2000,2000,0) T("fora do mapa",{F},Vector(9000,9000,-5000))
''')
