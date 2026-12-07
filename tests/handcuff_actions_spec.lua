local Item=require('modules/handcuff_item')
local L=require('modules/localization')
local oldGui=ImGui
local worn=false
local bridge={CuffInventory=function()return 'inventory status' end,WearingBlindfold=function()return worn end}
local api={player=function()return {} end,restrictions={getBridge=function()return bridge end}}
for _,language in ipairs({'en-us','zh-cn'}) do
    AAJ_TEST_LANGUAGE=language
    for _,entry in ipairs({
        {'AAJ-UI-151','giveCuffs'},{'AAJ-UI-152','giveKey'},{'AAJ-UI-153','wearCuffs'},
        {'AAJ-UI-154','unlock'},{'AAJ-UI-272','removeCuffs'},
        {'AAJ-UI-286','wearMask'},{'AAJ-UI-287','removeMask'}
    }) do
        local calls,text={},{}
        ImGui={CollapsingHeader=function()return false end,TextWrapped=function(value)text[value]=true end,
            GetContentRegionAvail=function()return 285,140 end,
            Button=function(value,width,height)
                assert(width==285 and height==0)
                return value==L(entry[1])
            end}
        Item.draw(api,function(command)calls[#calls+1]=command end)
        assert(#calls==1 and calls[1]==entry[2])
        assert(text[L(worn and 'AAJ-UI-288' or 'AAJ-UI-289')])
        worn=not worn
    end
end
ImGui=oldGui
print('Restraint panel: all seven actions dispatch once in both languages, current blindfold status displayed')
