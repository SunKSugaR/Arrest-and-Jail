local L=require('modules/localization')
local lookup,game,names=GetLocalizedTextByKey,Game,CName
-- Resolve every catalog entry through the engine shim in both languages.
-- Changing language must not require unloading cached gameplay modules.
for _,language in ipairs({'en-us','zh-cn'}) do
    AAJ_TEST_LANGUAGE=language
    for key,entry in pairs(AAJ_UI_TEXT) do assert(L(key)==entry[language],key) end
end
AAJ_TEST_LANGUAGE='en-us'
local sentence=L('AAJ-UI-001',12,1000)
assert(sentence=='Sentence remaining: 12 seconds | Fine paid: 1000')
AAJ_TEST_LANGUAGE='zh-cn'
assert(L(sentence)==string.format(AAJ_UI_TEXT['AAJ-UI-001']['zh-cn'],12,1000))
AAJ_TEST_LANGUAGE='en-us'
local Item=require('modules/handcuff_item')
local ready=Item.ready;Item.ready=true
local notices={}
local api={canAct=function()return true end,player=function()return {} end,
    notify=function(_,text)notices[#notices+1]=text end}
api.restrictions={getBridge=function()return {CuffAction=function()return 'need_key' end} end,sync=function()end}
assert(not Item.perform(api,4));assert(notices[1]==AAJ_UI_TEXT['AAJ-UI-133']['en-us'])
AAJ_TEST_LANGUAGE='zh-cn'
assert(not Item.perform(api,4));assert(notices[2]==AAJ_UI_TEXT['AAJ-UI-133']['zh-cn'])
Item.ready=ready
-- CET exposes native globals through Game; cover that path and safe English fallback.
GetLocalizedTextByKey=nil
CName={new=function(key)return key end}
Game={GetLocalizedTextByKey=function(key)return AAJ_UI_TEXT[key]['zh-cn'] end}
assert(L('AAJ-UI-023')==AAJ_UI_TEXT['AAJ-UI-023']['zh-cn'])
Game={GetLocalizedTextByKey=function(key)return key end}
assert(L('AAJ-UI-023')=='Surrender')
Game={GetLocalizedTextByKey=function()error('engine not ready')end}
assert(L('AAJ-UI-023')=='Surrender')
Game.GetSettingsSystem=function()return {GetVar=function(_,path,name)
    assert(path=='/language' and name=='OnScreen')
    return {GetValue=function()return {value='zh-cn'} end}
end}end
assert(L('AAJ-UI-023')==AAJ_UI_TEXT['AAJ-UI-023']['zh-cn'])
assert(L('unknown-key')=='unknown-key')
GetLocalizedTextByKey,Game,CName=lookup,game,names
AAJ_TEST_LANGUAGE='zh-cn'
print('Localization: full bilingual catalog, live language changes, native lookup, key-error fallbacks, and cached handcuff actions passed')
