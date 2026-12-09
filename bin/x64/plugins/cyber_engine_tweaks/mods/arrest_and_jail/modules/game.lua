local L = require('modules/localization')
local Adapter = {}
Adapter.__index = Adapter
local PREFIX = 'arrest_jail_v1_'

function Adapter.new()
    return setmetatable({message=L("AAJ-UI-100")},Adapter)
end

function Adapter:notify(text)
    local changed=self.message~=text
    self.message = text
    print('[Arrest and Jail] ' .. text)
    if changed then pcall(function()
        local bridge=self:arrestBridge()
        if bridge then bridge:ShowNotice(self:player(),text) end
    end) end
end

function Adapter:fact(name) return Game.GetQuestsSystem():GetFactStr(PREFIX .. name) end

function Adapter:readState()
    return AAJSentenceSnapshot.Read(Game.GetQuestsSystem())
end

function Adapter:arrestBridge()
    return Game.GetScriptableServiceContainer():GetService(CName.new('AAJArrestBridge'))
end

function Adapter:player() return Game.GetPlayer() end
function Adapter:custodyBridge()
    return Game.GetScriptableSystemsContainer():Get(CName.new('AAJCustodySystem'))
end
function Adapter:policeBridge()
    return Game.GetScriptableServiceContainer():GetService(CName.new('AAJPoliceAI'))
end
function Adapter:isKnockedDown()
    local bridge=self:arrestBridge()
    return bridge and bridge:IsKnockedDown(Game.GetPlayer()) or false
end

function Adapter:arrestOfficerNearby(radius)
    local bridge=self:arrestBridge()
    return bridge and bridge:OfficerNearby(Game.GetPlayer(),radius) or false
end

function Adapter:debt() return math.max(0, self:fact('debt')) end

function Adapter:canAct()
    if self.loading then return false,L("AAJ-UI-101") end
    local player=self:player()
    if not player or not player:IsAttached() then return false,L("AAJ-UI-102") end
    local reason=AAJSession.Get():Unavailable(player,false).value
    if reason and reason~='' and reason~='None' then return false,L(reason) end
    return true
end

function Adapter:stars() return tonumber(Game.GetPlayer():GetPreventionSystem():GetHeatStageAsInt()) end

return Adapter
