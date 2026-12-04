local HUD = require('modules/hud')
local state, stars, debt = {phase=0}, 0, 0
local api = {}
function api:readState() return state end
function api:stars() return stars end
function api:debt() return debt end
function api:position() return {x=0,y=0,z=0,yaw=0} end
function api:prisonReady() return self.ready ~= false end
local core = {pending=nil}
local config = {interactionDistance=1.25, officerDistance=15, finePerStar=1000,
    hudKeyLabels={interact='K'}}
local hud = HUD.new(api, core, config)
local function has(text, part) assert(text:find(part,1,true), text .. ' missing ' .. part) end
assert(hud:view() == nil)
stars=2
local view=hud:view(); has(view.status,'2000'); has(view.hint,'投降键')
stars=3; assert(hud:view()==nil)
core.pending={kind='police'}; has(hud:view().hint,'解除追捕'); core.pending=nil
state={phase=1,prisonMode=1,remaining=60,fine=2000,paid=500,
    bed={x=0,y=0,z=0,yaw=0},gate={x=0,y=-2,z=0,yaw=0}}
debt=1500
view=hud:view(); has(view.status,'01:00'); has(view.status,'1500'); has(view.hint,'[K]')
state.bed.x=2; has(hud:view().hint,'2.0 米')
state.remaining=0; has(hud:view().hint,'牢门内侧')
state.gate.y=0; has(hud:view().hint,'开门')
state.phase=2; has(hud:view().hint,'门外')
state.emergency=1; has(hud:view().hint,'转移确认')
state.phase=1; api.ready=false; has(hud:view().hint,'计时暂停'); api.ready=true
state.prisonMode=0; has(hud:view().hint,'跳过')
state={phase=0}; stars=0
local presented,hidden,released=0,0,0
local service={}
function service:Present(title,status,hint,notice)
    assert(type(title)=='string' and type(status)=='string' and type(hint)=='string')
    presented=presented+1; self.notice=notice; return true
end
function service:Hide() hidden=hidden+1 end
function service:Release() released=released+1 end
local missing=false
Game.GetScriptableServiceContainer=function() return {GetService=function(_,name)
    assert(name=='AAJNativeHUD'); if not missing then return service end
end} end
hud:notify('已释放')
hud:update(.25,true,false); assert(presented==1); has(service.notice,'已释放')
local ttl=hud.ttl
hud:update(90,false,false); assert(presented==1 and hud.ttl==ttl and hidden>0)
hud:update(90,true,true); assert(presented==1 and hud.ttl==ttl)
hud:update(8,true,false); assert(presented==1) -- expired idle notices hide
hud:notify('新的通知'); hud:update(.25,true,false); assert(presented==2)
hud:update(.25,true,false,'test fault'); assert(presented==3)
hud:reset(); assert(released==1 and hud:view()==nil and hud.ttl==0)
-- Missing bridge / failing Ink call stays within HUD; a later retry can recover.
missing=true; hud:notify('test'); hud:update(.25,true,false); assert(hud.error)
missing=false; hud:update(1,true,false); assert(presented==3)
hud:update(2,true,false); assert(presented==4 and hud.error==nil)
function service:Present() error('Ink unavailable') end
hud:update(.25,true,false); has(hud.error,'Ink unavailable')
assert(state.phase==0 and debt==1500 and core.pending==nil)
hud:reset(); assert(hud.error==nil and hud.notice==nil)
print('HUD: contextual distance hints, labels, notices, menu/overlay gating, load cleanup and isolated failures passed')
