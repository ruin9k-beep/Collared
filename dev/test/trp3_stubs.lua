-- trp3_stubs.lua - stands in for the parts of TRP3 around the files trp3.py
-- loads from dev/refs (its UI, events, settings), so profiles, inventory
-- and auras are TRP3's own code.
-- permissive stand-in for everything of TRP3's UI
local mt = {}
function MAGIC() return setmetatable({}, mt) end
mt.__index = function(t,k) if k=="GetText" then return function() return "" end end local v=MAGIC(); rawset(t,k,v); return v end
mt.__call = function() return MAGIC() end
mt.__concat = function(a,b) return tostring(a)..tostring(b) end
mt.__tostring = function() return "?" end
function hooksecurefunc(a,b,c) if type(a)=="table" then local o=a[b]; a[b]=function(...) local r={o(...)}; c(...); return unpack(r) end
  else local o=_G[a]; _G[a]=function(...) local r={o(...)}; b(...); return unpack(r) end end end
function strjoin(sep, ...) return table.concat({...}, sep) end
function strsplit(sep, s) local o={} for p in (s..sep):gmatch("(.-)"..sep:gsub("%p","%%%0")) do o[#o+1]=p end return unpack(o) end
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
UNKNOWN="Unknown"
LibStub=MAGIC(); AnchorUtil=MAGIC(); GridLayoutMixin=MAGIC(); SecondsFormatter=MAGIC(); SecondsFormatterMixin={}
function CreateFromMixins() return setmetatable({}, mt) end
function CreateFramePool() return MAGIC() end
C_Timer.NewTimer=function() return {Cancel=function() end} end
TRP3_ProfileManager=MAGIC(); TRP3_ProfileCreateDialog=MAGIC(); TRP3_FunctionUtil=MAGIC(); TRP3_MenuUtil=MAGIC(); TRP3_IconUtil={SerializeIcon=function() return "icon" end}
TRP3_AuraBarFrame=MAGIC(); TRP3_AuraFrameCollapseAndExpandButton=MAGIC(); TRP3_AuraTooltip=MAGIC(); TRP3_InspectionFrame=MAGIC(); TRP3_ExchangeFrame=MAGIC(); TRP3_DropSearchFrame=MAGIC()
StackSplitFrame=MAGIC(); TRP3_Dashboard=MAGIC(); TRP3_CastingBarFrame=MAGIC(); TRP3_SoundsHistoryFrame=MAGIC(); TRP3_LauncherUtil=MAGIC()
ColorManager=MAGIC(); Enum=MAGIC(); AddOn_TotalRP3=MAGIC(); TRP3_ToolFrame=MAGIC(); UnitSex=function() return 2 end
-- event registries
local function Reg() local cbs={} return {On=function(e,f) cbs[e]=cbs[e] or {}; table.insert(cbs[e],f) end, Fire=function(e,...) for _,f in ipairs(cbs[e] or {}) do f(e,...) end end} end
local core=Reg()
TRP3_Addon={ __reg=core, TriggerEvent=function(self,e,...) core.Fire(e,...) end, RegisterCallback=function() end }
TRP3_Addon.Events=setmetatable({}, {__index=function(t,k) return k end})
TRP3_Addon.NewModule=function() local r=Reg(); return { __reg=r, IsEventValid=function(self,e) return self.Events[e]~=nil end } end
TRP3_API=MAGIC()
TRP3_API.InitCallbackRegistryWithEvents=function(self) return {Fire=function(_,e,...) self.__reg.Fire(e,...) end} end
TRP3_API.RegisterCallback=function(src,e,f) if rawget(src,"__reg") then src.__reg.On(e,f) end end
TRP3_API.CreateCallbackGroup=function() return MAGIC() end
TRP3_API.Log=function() end
local cfg={}; TRP3_CFG=cfg
TRP3_API.configuration={registerConfigKey=function(k,v) if cfg[k]==nil then cfg[k]=v end end,getValue=function(k) return cfg[k] end,setValue=function(k,v) cfg[k]=v end,registerConfigurationPage=function() end}
TRP3_API.globals={empty={},version=1000,player_id="Tester-TestRealm",addon=TRP3_Addon,player_character={race="Orc"},player_given_name="Tester"}
local n=tonumber(tostring({}):match("0x(%x+)"):sub(-6),16)
local function copy(d,s) for k,v in pairs(s) do if type(v)=="table" then d[k]={}; copy(d[k],v) else d[k]=v end end end
TRP3_MSG={}
TRP3_API.utils={table={copy=copy},str={id=function() n=n+1 return "id"..n.."x" end,color=function() return "" end,icon=function() return "" end},message={displayMessage=function(m) table.insert(TRP3_MSG,tostring(m)) end,type={}},music=MAGIC()}
TRP3_API.loc=setmetatable({}, {__index=function(t,k) if k=="GetLocales" then return function() return {} end end return k end})
TRP3_API.module={isModuleLoaded=function() return EXTMOD~=false end,registerModule=function(m) EXT_MODULE=m end}
TRP3_API.extended=nil
TRP3_API.quest={}
TRP3_BACKDROP_COLOR_CREAMY_BROWN=MAGIC(); TRP3_AutomationUtil=MAGIC(); SOUNDKIT=MAGIC(); ChatTypeInfo=MAGIC(); TRP3_TooltipTemplates=MAGIC(); TRP3_AuraFrame=MAGIC(); GameTooltip=GameTooltip
local q={} ; C_Timer.After=function(s,f) table.insert(q,{at=GetTime()+s,f=f}) end
local adv=MOCK.Advance; MOCK.Advance=function(dt) adv(dt); local d={} for i=#q,1,-1 do if q[i].at<=GetTime() then table.insert(d,1,table.remove(q,i)) end end for _,t in ipairs(d) do t.f() end end
