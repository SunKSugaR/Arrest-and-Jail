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
function api:arrestBridge()return{Diagnostic=function()return 'down=false' end}end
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
json,io=oldJSON,oldIO
print('Arrest trace: effective switches, gate reason, deduplication, bounded history and nonfatal I/O failure passed')
