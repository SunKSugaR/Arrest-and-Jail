local L=require('modules/localization')
local Settings = require('modules/settings')
local oldIO, oldJSON, oldGetMod, oldImGui, oldGame, oldCName = io, json, GetMod, ImGui, Game, CName
local saved, corrupt, failWrite
local function copy(t) local out={}; for k,v in pairs(t or {}) do out[k]=v end; return out end
json={decode=function() if corrupt then error('invalid JSON') end; return copy(saved) end,
    encode=function(v) return copy(v) end}
io={open=function(_,mode)
    if mode=='r' then
        if saved then return {read=function() return 'data' end,close=function()return true end} end
    else
        if failWrite then return nil,'read only' end
        return {write=function(_,v)saved=copy(v);return true end,close=function()return true end}
    end
end}
local function config()return dofile(MOD_PATH..'/config.lua')end
local c=config(); local s=Settings.new(c)
assert(c.finePerStar==1000 and not s.native)
GetMod=function()return nil end;s:registerNative();assert(not s.native)
local options={};for _,option in ipairs(Settings.options) do options[option.key]=option end
local fine, seconds, distance=options.finePerStar,options.secondsPerStar,options.officerDistance
local automatic=options.knockdownArrest
local police=options.policeControlAI
assert(c.prisonCombatRestriction==false and c.prisonPoliceSuppression==false)
assert(s:set(options.prisonCombatRestriction,true) and c.prisonCombatRestriction)
assert(s:set(options.prisonPoliceSuppression,true) and c.prisonPoliceSuppression)
assert(not s:set(options.prisonCombatRestriction,1))
assert(c.custodyEnabled==false)
assert(s:set(options.custodyEnabled,true) and c.custodyEnabled and saved.custodyEnabled)
assert(c.policeControlAI==false)
assert(s:set(police,true) and c.policeControlAI and saved.policeControlAI)
assert(not s:set(police,'true'))
assert(s:set(automatic,false) and c.knockdownArrest==false)
assert(not s:set(automatic,1))
assert(s:set(fine,2500));assert(s:set(distance,17.5))
assert(c.finePerStar==2500 and c.officerDistance==17.5)
assert(saved.finePerStar==2500 and saved.officerDistance==17.5)
assert(not s:set(seconds,-1) and not s:set(seconds,0/0) and not s:set(seconds,10.5))
assert(not s:set(fine,math.huge))
local reloaded=config();Settings.new(reloaded);assert(reloaded.finePerStar==2500)
saved.secondsPerStar='bad';saved.pollInterval=0
local clean=config();Settings.new(clean);assert(clean.secondsPerStar==60 and clean.pollInterval==.25)
corrupt=true;local broken=config();local bad=Settings.new(broken)
assert(bad.error and broken.finePerStar==1000);corrupt=false
failWrite=true;assert(not s:set(fine,3000) and c.finePerStar==2500 and s.error);failWrite=false
local registered={}
GetMod=function(name)
    assert(name=='nativeSettings')
    return {addTab=function(path)assert(path=='/arrestAndJail')end,addSubcategory=function()end,
        addSwitch=function(_,label,_,current,default,cb)
            registered[label]={value=current,default=default,callback=cb}
        end,
        addRangeInt=function(_,label,_,_,_,_,current,default,cb)
            registered[label]={value=current,default=default,callback=cb}
        end,
        addRangeFloat=function(_,label,_,_,_,_,format,current,default,cb)
            assert(format=='%.2f');registered[label]={value=current,default=default,callback=cb}
        end}
end
s:registerNative();assert(s.native)
registered[L(seconds.label)].callback(120);registered[L(distance.label)].callback(25.5)
assert(c.secondsPerStar==120 and c.officerDistance==25.5 and c.finePerStar==2500)
assert(registered[L(fine.label)].default==1000)
GetMod=function()error('unavailable')end;s:registerNative();assert(not s.native and s.error)
ImGui={TextWrapped=function()end,Checkbox=function(_,value)return value,false end,SliderInt=function(label,value)
    return label==L(fine.label) and 4000 or value,label==L(fine.label)
end,SliderFloat=function(_,value)return value,false end}
s:draw();assert(c.finePerStar==4000 and saved.finePerStar==4000)
local nativeValues={finePerStar=700,secondsPerStar=180,gameHoursPerStar=12,officerDistance=17.5,knockdownArrest=true,policeControlAI=false}
Game={GetScriptableServiceContainer=function()return{GetService=function(_,name)
    assert(name=='AAJSettingsBridge')
    return{IsAvailable=function()return true end,GetSettings=function()return nativeValues end}
end}end}
CName={new=function(v)return v end}
GetMod=function()error('Mod Settings must take precedence')end
assert(s:registerNative() and s.backend=='Mod Settings')
assert(c.finePerStar==700 and c.secondsPerStar==180 and c.officerDistance==17.5)
assert(c.knockdownArrest==true)
assert(c.policeControlAI==false)
nativeValues.policeControlAI=true;s:sync();assert(c.policeControlAI==true)
nativeValues.prisonCombatRestriction=false;nativeValues.prisonPoliceSuppression=true
s:sync();assert(c.prisonCombatRestriction==false and c.prisonPoliceSuppression==true)
nativeValues.knockdownArrest=false;s:sync();assert(c.knockdownArrest==false)
nativeValues.secondsPerStar=240;s:sync();assert(c.secondsPerStar==240)
nativeValues.finePerStar=-1;s:sync();assert(c.finePerStar==700)
assert(saved.finePerStar==4000) -- fallback file must not overwrite Mod Settings persistence
io,json,GetMod,ImGui,Game,CName=oldIO,oldJSON,oldGetMod,oldImGui,oldGame,oldCName

print('Settings: persistence, validation, corrupt data, write failure, Native Settings callbacks and CET fallback passed')
