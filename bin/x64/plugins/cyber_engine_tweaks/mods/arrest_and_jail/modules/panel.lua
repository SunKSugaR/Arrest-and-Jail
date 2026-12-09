local L=require('modules/localization')
local version=require('modules/version')
local Item=require('modules/handcuff_item')
local Panel={}

local colors={
    {'WindowBg',       .044,.075,.093,.98},
    {'TitleBg',        .075,.145,.170,1},
    {'TitleBgActive',  .075,.215,.250,1},
    {'Border',         .170,.340,.370,1},
    {'Separator',      .190,.420,.445,1},
    {'Text',           .905,.940,.945,1},
    {'Button',         .105,.225,.255,1},
    {'ButtonHovered',  .145,.340,.375,1},
    {'ButtonActive',   .175,.410,.435,1},
    {'Tab',            .070,.145,.165,1},
    {'TabHovered',     .145,.340,.375,1},
    {'TabSelected',    .105,.310,.335,1},
    {'TabActive',      .105,.310,.335,1},
    {'CheckMark',      .380,.870,.850,1},
    {'SliderGrab',     .380,.770,.760,1},
}

local function actionButton(key)
    local width=ImGui.GetContentRegionAvail()
    local label=L(key)
    if ImGui.CalcTextSize(label)+18>width then label=label:gsub(' / ',' /\n') end
    return ImGui.Button(label,width,0)
end

local function action(execute,command,key)
    if actionButton(key) then execute(command) end
end

local function overview(api,state,execute)
    if state.phase==3 then ImGui.TextWrapped(L("AAJ-UI-000"))
    elseif state.phase~=0 then ImGui.TextWrapped(L("AAJ-UI-001",state.remaining,state.paid))
    elseif (state.escapeCase or 0)>0 then ImGui.TextWrapped(L(state.escapeCase>=3 and "AAJ-UI-280" or "AAJ-UI-278")) end
    action(execute,'surrender',"AAJ-UI-023")
    action(execute,'pay',"AAJ-UI-022")
    action(execute,'emergency',"AAJ-UI-003")
end

local function facilities(api,state,execute)
    if api.prison then
        ImGui.TextWrapped(L("AAJ-UI-015")..L(api.prison:selectedFacility()==2 and "AAJ-UI-016" or "AAJ-UI-017"))
        action(execute,'ordinary',"AAJ-UI-018")
        action(execute,'severe',"AAJ-UI-019")
        action(execute,'visit',"AAJ-UI-020")
        action(execute,'admitFree',"AAJ-UI-267")
    end
    ImGui.TextWrapped(L("AAJ-UI-266"))
end

local function recovery(api,state,execute)
    action(execute,'property',"AAJ-UI-012")
    if state.phase~=0 and state.prisonMode~=1 then action(execute,'legacyRelease',"AAJ-UI-024") end
    action(execute,'export',"AAJ-UI-269")
    action(execute,'reset',"AAJ-UI-026")
    local updates=Game.GetScriptableServiceContainer():GetService(CName.new('AAJUpdateCheck'))
    if updates then
        if updates:Available() then
            if actionButton("AAJ-UI-318") then updates:Check() end
            local _,changed=ImGui.Checkbox(L("AAJ-UI-319"),updates:Enabled())
            if changed then updates:Toggle() end
        end
        local status=updates:StatusText()
        if status~='' then ImGui.TextWrapped(status) end
    end
end

local pages={
    {'AAJ-UI-303',overview},
    {'AAJ-UI-255',facilities},
    {'AAJ-UI-304',function(api,_,execute) Item.draw(api,execute) end},
    {'AAJ-UI-004',function(api,state,execute,settings) settings:draw() end},
    {'AAJ-UI-306',recovery},
}

local function body(api,settings,execute,fault)
    local state=api:readState()
    local facility=api.prison and api.prison:getFacility(state)
    local debt=api:debt()
    local heading=L("AAJ-UI-298")
    local name=facility and L(facility==2 and "AAJ-UI-016" or "AAJ-UI-017")
    local due=L("AAJ-UI-002",debt)
    local status=facility and api.prison:statusText() or L("AAJ-UI-032")
    ImGui.PushStyleColor(ImGuiCol.Text,.38,.87,.85,1)
    ImGui.Text(heading)
    ImGui.PopStyleColor(1)
    if name then ImGui.SameLine();ImGui.Text(name) end
    local used=ImGui.CalcTextSize(heading)+ImGui.CalcTextSize(name or "")
    if used+ImGui.CalcTextSize(due)+32<=ImGui.GetContentRegionAvail() then ImGui.SameLine(0,18) end
    if debt>0 then ImGui.PushStyleColor(ImGuiCol.Text,1,.74,.36,1) end
    ImGui.Text(due)
    if debt>0 then ImGui.PopStyleColor(1) end
    ImGui.TextWrapped(status)
    ImGui.Separator()

    local selected
    if ImGui.BeginTabBar('##AAJPages') then
        for _,page in ipairs(pages) do
            if ImGui.BeginTabItem(L(page[1])..'###'..page[1]) then
                selected=page
                ImGui.EndTabItem()
            end
        end
        ImGui.EndTabBar()
    end
    if selected then
        local visible=ImGui.BeginChild('##body-'..selected[1],0,0,false)
        local ok,err=pcall(function()
            if not visible then return end
            if fault then ImGui.TextWrapped(L("AAJ-UI-265")) end
            selected[2](api,state,execute,settings)
            ImGui.Spacing()
            ImGui.Separator()
            ImGui.TextWrapped(L(api.message))
        end)
        ImGui.EndChild()
        if not ok then error(err,0) end
    end
end

function Panel.draw(api,settings,execute,fault)
    local screenW,screenH=GetDisplayResolution()
    if screenW<=0 or screenH<=0 then return end
    local maxW,maxH=math.floor(screenW*.94),math.floor(screenH*.80)
    ImGui.SetNextWindowSizeConstraints(math.min(330,maxW),math.min(225,maxH),maxW,maxH)
    ImGui.SetNextWindowSize(math.min(540,maxW),math.min(320,maxH),ImGuiCond.FirstUseEver)
    local pushed=0
    for _,color in ipairs(colors) do
        local slot=ImGuiCol[color[1]]
        if slot~=nil then
            ImGui.PushStyleColor(slot,unpack(color,2))
            pushed=pushed+1
        end
    end
    -- The stable ID gives old 281 x 1396 layouts a fresh default and keeps
    -- subsequent player resizes across releases and language changes.
    local visible=ImGui.Begin(L("AAJ-UI-253").."  /  "..version.."###AAJControlPanel")
    local ok,err=true,nil
    if visible then ok,err=pcall(body,api,settings,execute,fault) end
    ImGui.End()
    ImGui.PopStyleColor(pushed)
    if not ok then error(err,0) end
end

return Panel
