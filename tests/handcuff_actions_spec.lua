local Item=require('modules/handcuff_item')
local ready,err,gui=Item.ready,Item.error,ImGui
local allowed,reason=true,nil
local player={}
local calls,syncs,notices={},0,{}
local result='received'
local bridge={CuffAction=function(_,p,action)
    assert(p==player);calls[#calls+1]=action;return result
end,CuffInventory=function(_,p)assert(p==player);return 'inventory status' end}
local api={player=function()return player end,
    canAct=function(_,recovery)assert(type(recovery)=='boolean');return allowed,reason end,
    notify=function(_,text)notices[#notices+1]=text end}
api.restrictions={getBridge=function()return bridge end,sync=function()syncs=syncs+1 end}
Item.ready=true
local labels={'领取手铐','领取手铐钥匙','佩戴手铐','用钥匙解锁手铐','应急取下手铐'}
local outcomes={'received','already_owned','equip_requested','unlocked','emergency_removed'}
for i,label in ipairs(labels) do
    result=outcomes[i]
    ImGui={TextWrapped=function()end,Button=function(text)return text==label end}
    Item.draw(api);assert(#calls==i and calls[i]==i and syncs==i)
end
result='need_key';assert(not Item.perform(api,4));assert(notices[#notices]:find('没有手铐钥匙',1,true))
result='need_cuffs';assert(not Item.perform(api,3));assert(notices[#notices]:find('先领取手铐',1,true))
result='inventory_hidden';assert(not Item.perform(api,1));assert(notices[#notices]:find('显示检查未通过',1,true))
result='slot_unavailable';assert(not Item.perform(api,3));assert(notices[#notices]:find('并非已确认被占用',1,true))
result='slot_pending';assert(not Item.perform(api,3));assert(notices[#notices]:find('正在加载',1,true))
result='equipped';assert(Item.perform(api,3));assert(notices[#notices]:find('已戴上',1,true))
result='equip_failed';assert(not Item.perform(api,3));assert(notices[#notices]:find('已取消',1,true))
local count=#calls
api.loading=true;assert(not Item.perform(api,1));assert(#calls==count);api.loading=false
allowed=false;reason='scene denied';assert(not Item.perform(api,3));assert(#calls==count)
allowed=true;Item.ready=false;Item.error='bad record'
assert(not Item.perform(api,1));assert(#calls==count)
result='emergency_removed';assert(Item.perform(api,5));assert(#calls==count+1)
bridge=nil;assert(not Item.perform(api,5))
Item.ready,Item.error,ImGui=ready,err,gui
print('Handcuff controls: every button reaches native action, missing key/item reports failure, scene/load/resource gates, recovery and immediate restriction reconciliation passed')
