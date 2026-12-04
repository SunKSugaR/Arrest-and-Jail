local Trace=require('modules/arrest_trace')
local oldJSON,oldIO=json,io
local writes,fail=0,false
local function encode(t)
    if type(t)~='table' then return tostring(t) end
    local keys={};for k in pairs(t) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)return tostring(a)<tostring(b)end)
    local out={};for _,k in ipairs(keys) do out[#out+1]=tostring(k)..'='..encode(t[k]) end
    return '{'..table.concat(out,',')..'}'
end
json={encode=encode}
io={open=function()
    if fail then return nil,'test write failure' end
    return {write=function()writes=writes+1;return true end,close=function()return true end}
end}
local api={heat=2,phase=0,allowed=true}
function api:canAct() return self.allowed,self.allowed and nil or 'restricted' end
function api:readState()return{phase=self.phase}end
function api:stars()return self.heat end
function api:player()return self end
function api:arrestBridge()return{Diagnostic=function()return 'down=false' end,
    ClearDiagnostic=function()return 'received=1 after=0' end}end
function api:policeBridge()return{Diagnostic=function()return 'meleeHits=0' end}end
local core={arrestStatus='no down'}
local config={policeControlAI=false,knockdownArrest=true,knockdownDistance=5}
local trace=Trace.new(api,core,config)
trace:sample(.25);assert(writes==0)
trace:sample(.25);assert(writes==1 and #trace.history==1)
trace:sample(.5);assert(writes==1,'unchanged samples must not write again')
config.policeControlAI=true;trace:sample(.5);assert(writes==2 and trace.history[2].aiEnabled)
api.allowed=false;trace:sample(.5);assert(trace.history[3].gate=='restricted')
fail=true;api.allowed=true;trace:sample(.5);assert(trace.warned,'diagnostic failure must be caught')
fail=false
for n=1,90 do core.arrestStatus=tostring(n);trace:sample(.5)end
assert(#trace.history==80,'history must stay bounded')
api.heat=0;trace:sample(.5);local previous=writes;trace:sample(.5);assert(writes==previous)
-- A broken gameplay gate must not hide independently readable engine evidence.
api.heat=2
local goodGate=api.canAct
function api:canAct() error('No matching overload: regression injection') end
trace:sample(.5,'gameplay_gate','latched failure')
local row=trace.history[#trace.history]
assert(row.errors.allowed:find('No matching overload',1,true))
assert(row.ai=='meleeHits=0' and row.player=='down=false' and row.stars==2)
assert(row.stage=='gameplay_gate' and row.fault=='latched failure')
api.canAct=goodGate
-- Fault capture works even if every API lookup is unavailable.
local unavailable=setmetatable({},{__index=function()error('game API must not be called')end})
local faultTrace=Trace.new(unavailable,core,config)
faultTrace:recordFault('gameplay_gate','same failure')
local faultWrites=writes
faultTrace:recordFault('gameplay_gate','same failure')
assert(writes==faultWrites and #faultTrace.history==1)
assert(faultTrace.history[1].kind=='runtime_error')
fail=true;faultTrace:recordFault('police_update','different failure');fail=false
-- Startup facility failure must be captured without wanted stars, and survive
-- the high-frequency ring being filled by a later pursuit.
local checkpoints=Trace.new(api,core,config)
api.heat=0
api.prison={diagnostic=function()return{ready=false,failed=true,reason='bed_not_ready'}end}
checkpoints:sample(.5)
assert(#checkpoints.history==1 and checkpoints.checkpoints[1].prison.failed)
api.heat=1
api.prison={diagnostic=function()return{ready=true,failed=false,reason='ready'}end}
for i=1,100 do core.arrestStatus=tostring(i);checkpoints:sample(.5) end
assert(#checkpoints.history==80 and checkpoints.checkpoints[1].prison.reason=='bed_not_ready')
assert(checkpoints.history[80].clearWanted=='received=1 after=0')
json,io=oldJSON,oldIO
print('Arrest trace: independent probes after gate failure, API-free fault capture, deduplication, bounded history and nonfatal I/O failure passed')
