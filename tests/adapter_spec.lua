local function eq(a,b)assert(a==b,tostring(a)..' ~= '..tostring(b))end
local player={IsAttached=function()return true end,GetPreventionSystem=function()return {GetHeatStageAsInt=function()return 0 end} end}
local q={GetFact=function()return 0 end,GetFactStr=function()return 0 end}
Game={GetPlayer=function()return player end,GetQuestsSystem=function()return q end}
CName={new=function(v)return v end}
NewObject=function(name)return setmetatable({}, {__index=_G[name]}) end
local arrestBridge={}
local callbacks, hotkeys, observers={},{},{}
local sessionID=0
local prefs={selected=1}
local session={CurrentSession=function()return sessionID end,Preferences=function()return prefs end}
AAJSession={Get=function()return session end}
function session:Unavailable()return {value=''} end
local nativeValues={}
local settingsService={GetSettings=function()return nativeValues end,IsAvailable=function()return false end}
-- Round-trip the CET preference file without touching a player's JSON.
do
    local View=require('modules/runtime_view')
    local oldIO,oldJSON,oldOS=io,json,os
    local disk={['prison.json']='original'}
    local layout={selectedFacility=2,activeFacility={id=2,origin={x=-12.345,y=0,z=1,yaw=10}},
        previewReturn={x=2,y=-3,z=4,yaw=-5},legacyField='preserved'}
    json={decode=function(text) eq(text,'original');return layout end,
        encode=function(value)eq(value.legacyField,'preserved');eq(value.selectedFacility,1);return 'updated' end}
    io={open=function(path,mode)
        if mode=='r' and not disk[path] then return nil end
        return {read=function()return disk[path] end,write=function(_,value)disk[path]=value;return true end,
            close=function()return true end}
    end}
    os={rename=function(a,b)disk[b]=disk[a];disk[a]=nil;return true end,remove=function(p)disk[p]=nil end}
    local view=View.new(session)
    view:import()
    eq(prefs.selected,2);eq(prefs.activeOrigin.x,-12345);eq(prefs.previewReturn.yaw,-5000)
    prefs.selected=1;prefs.activeOrigin=nil
    view:persist(prefs)
    eq(layout.activeFacility,nil);eq(layout.previewReturn.y,-3)
    eq(disk['prison.json.bak'],'original');eq(disk['prison.json'],'updated')
    layout.origin={x='invalid'}
    eq(pcall(View.new,session),false)
    io,json,os=oldIO,oldJSON,oldOS
end
Game.GetScriptableSystemsContainer=function()return{Get=function(_,name)
    eq(name,'AAJCustodySystem');return nil
end}end
Game.GetScriptableServiceContainer=function() return {GetService=function(_,name)
    assert(name~='AAJHudService','Retired custom HUD must not be accessed')
    if name=='AAJSession' then return session end
    if name=='AAJSettingsBridge' then return settingsService end
    if name=='AAJArrestBridge' then return arrestBridge end
    return nil
end} end
registerForEvent=function(k,f) callbacks[k]=f end
registerHotkey=function(k,_,f) hotkeys[k]=f end
Observe=function(class,method,f) observers[class .. '.' .. method]=f end
dofile(MOD_PATH .. '/init.lua')
assert(callbacks.onInit and callbacks.onUpdate and callbacks.onDraw and callbacks.onOverlayOpen)
local n=0; for _ in pairs(hotkeys) do n=n+1 end; eq(n,0)
callbacks.onInit()
-- No ImGui access at all during normal gameplay.
callbacks.onDraw()
assert(not observers['PlayerPuppet.OnGameAttached'] and not observers['LoadingScreenProgressBarController.SetProgress'])
callbacks.onUpdate(60)
sessionID=1
callbacks.onUpdate(.25)
print('CET entry: initialization, lifecycle, loading and no legacy hotkey registrations passed')
-- Exercise the synchronous handoff. Gameplay gates and wallet operations run
-- in redscript; these bridge tests cover the transient state supplied by CET.
local contextHandler=assert(observers['AAJSession.CheckCommand'])
local dispatch=assert(observers['AAJSession.OnControllerCommand'])
local function check(command,origin,fromOverlay)
    local context={}
    contextHandler(session,context,command,origin,fromOverlay)
    return context
end
-- The CET observer must never start an arrest, checkout or property transfer.
for _,command in ipairs({'surrender','emergency','property','visit','admitFree'}) do
    dispatch(session,command,sessionID)
end
eq(check('pay',sessionID,false).transferPending,nil)
eq(check('pay',sessionID,true).releaseAttemptFinished,nil)
callbacks.onOverlayOpen()
eq(check('pay',sessionID,false).blocked,true)
eq(check('pay',sessionID,true).blocked,false)
callbacks.onOverlayClose()
sessionID=0;callbacks.onUpdate(0);eq(check('pay',0,true).blocked,true)
sessionID=3;eq(check('pay',2,false).blocked,true);callbacks.onUpdate(0)
eq(nativeValues.customProfiles,false)
local config=require('config')
config.offenderProfiles=require('modules/profiles').defaults
dispatch(session,'reset',sessionID)
eq(nativeValues.customProfiles,true);eq(nativeValues.profiles[2].facility,2)
config.offenderProfiles=nil
dispatch(session,'reset',sessionID)
eq(nativeValues.customProfiles,false)
print('Session handoff: configuration import, overlay capture and native command ownership passed')
assert(package.loaded['modules/hud']==nil, 'Retired HUD must not be loaded')
print('UI regression: normal gameplay never loads the retired HUD or calls ImGui')
-- Drive one page per frame, including collapsed windows and short screens.
local begins,ends,children,tabs,colors=0,0,0,0,0
local selected='AAJ-UI-303'
local expanded,screenW,screenH=true,1920,1080
local width,height,maxWidth,maxHeight
local buttonWidths={}
local shown=false
local function noop()end
local function checkReleaseText(message)
    assert(not tostring(message):find('slotItem=',1,true),tostring(message))
    assert(not tostring(message):find('configuredCombat=',1,true),tostring(message))
    assert(message~=require('modules/localization')("AAJ-UI-265"),tostring(message))
    if message==require('modules/localization')('AAJ-UI-298') then shown=true end
end
GetDisplayResolution=function()return screenW,screenH end
ImGuiCond={FirstUseEver=4}
ImGuiCol=setmetatable({},{__index=function(_,name)return name end})
ImGui={Begin=function(title)
        eq(title,require('modules/localization')('AAJ-UI-253')..'  /  '..require('modules/version')..'###AAJControlPanel')
        begins=begins+1
        return expanded
    end,
    End=function()ends=ends+1 end,
    SetNextWindowSize=function(w,h,cond)eq(cond,4);width,height=w,h end,
    SetNextWindowSizeConstraints=function(w,h,mw,mh)assert(w<=mw and h<=mh);maxWidth,maxHeight=mw,mh end,
    PushStyleColor=function(k)assert(k);colors=colors+1 end,PopStyleColor=function(n)colors=colors-n;assert(colors>=0)end,
    GetContentRegionAvail=function()return width-20,220 end,
    CalcTextSize=function(label)return #label*8,16 end,SameLine=noop,Spacing=noop,Separator=noop,
    BeginTabBar=function()tabs=tabs+1;return true end,EndTabBar=function()tabs=tabs-1 end,
    BeginTabItem=function(label)return label:find('###'..selected,1,true)~=nil end,EndTabItem=noop,
    BeginChild=function()children=children+1;return true end,EndChild=function()children=children-1 end,
    Checkbox=function(_,value)return value,false end,Text=checkReleaseText,TextWrapped=checkReleaseText,
    Button=function(_,w)buttonWidths[#buttonWidths+1]=w or false;return false end,CollapsingHeader=function()return true end,
    SliderInt=function(_,value)return value,false end,SliderFloat=function(_,value)return value,false end}
local panel={}
local checkPanel=assert(observers['AAJSession.CheckPanel'])
checkPanel(session,panel);eq(panel.available,true)
local ui=ImGui;ImGui=nil;checkPanel(session,panel);eq(panel.available,false);ImGui=ui
callbacks.onOverlayOpen()
for _,page in ipairs({{'AAJ-UI-303',3},{'AAJ-UI-255',4},{'AAJ-UI-304',7},{'AAJ-UI-004',0},{'AAJ-UI-306',3}}) do
    selected=page[1];buttonWidths={};callbacks.onDraw()
    eq(#buttonWidths,page[2])
    for _,w in ipairs(buttonWidths) do eq(w,width-20) end
    eq(children,0);eq(colors,0);eq(tabs,0)
end
assert(shown and begins==5 and ends==5);eq(width,540);eq(height,320)
selected='AAJ-UI-303'
screenW,screenH=480,360;expanded=false;callbacks.onDraw()
assert(height<=screenH*.8 and width<=screenW*.94 and maxWidth<=screenW and maxHeight<=screenH*.8)
eq(ends,6);eq(colors,0)
expanded=true
local payments=0
function session:Execute(command,origin,fromOverlay)
    eq(command,'pay');eq(origin,sessionID);eq(fromOverlay,true)
    eq(check(command,origin,true).blocked,false)
    payments=payments+1
    observers['AAJSession.OnActionNotice'](self,'AAJ-UI-068',700,800)
end
ImGui.Button=function(label)return label==require('modules/localization')('AAJ-UI-022') end
callbacks.onDraw();eq(payments,1)
ImGui.Button=function()return false end
AAJ_TEST_LANGUAGE='en-us';callbacks.onDraw();assert(begins==8 and ends==8 and colors==0)
AAJ_TEST_LANGUAGE='zh-cn'
callbacks.onOverlayClose();callbacks.onDraw();assert(begins==8)
local priorContainer=Game.GetScriptableServiceContainer
local checks,toggles=0,0
local updates={
    Available=function()return true end, Enabled=function()return false end,
    Check=function()checks=checks+1 end, Toggle=function()toggles=toggles+1 end,
    StatusText=function()return 'Nexus status' end,
}
Game.GetScriptableServiceContainer=function()
    local container=priorContainer()
    local priorGet=container.GetService
    container.GetService=function(self,name)
        if name=='AAJUpdateCheck' then return updates end
        return priorGet(self,name)
    end
    return container
end
callbacks.onOverlayOpen()
selected='AAJ-UI-306'
callbacks.onDraw();eq(checks,0);eq(toggles,0)
ImGui.Button=function(label,w,h)
    eq(w,width-20)
    eq(h,0)
    return label==require('modules/localization')('AAJ-UI-318')
end
ImGui.Checkbox=function(label,value)return not value,label==require('modules/localization')('AAJ-UI-319') end
callbacks.onDraw();eq(checks,1);eq(toggles,1)
updates.Available=function()return false end
callbacks.onDraw();eq(checks,1);eq(toggles,1)
Game.GetScriptableServiceContainer=priorContainer
callbacks.onOverlayClose()
ImGui=nil
print('CET panel: five pages, saved-size policy, small displays, collapsed window and balanced ImGui scopes')

-- An unavailable configuration frontend cannot acquire or stop the native loop.
local oldGet=settingsService.GetSettings
settingsService.GetSettings=function()error('injected settings failure')end
callbacks.onUpdate(1)
eq(check('surrender',sessionID,false).blocked,false)
settingsService.GetSettings=oldGet
sessionID=sessionID+1
callbacks.onUpdate(1)
eq(check('surrender',sessionID,false).blocked,false)
print('Configuration failure leaves native command handling available')
