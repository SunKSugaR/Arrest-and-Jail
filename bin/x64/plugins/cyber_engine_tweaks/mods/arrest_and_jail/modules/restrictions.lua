local Restrictions={}
Restrictions.__index=Restrictions

function Restrictions.new(api)
    return setmetatable({api=api},Restrictions)
end

function Restrictions:getBridge()
    if not self.bridge then
        local ok,bridge=pcall(function()
            return Game.GetScriptableServiceContainer():GetService(CName.new('AAJPrisonRestrictions'))
        end)
        if ok then self.bridge=bridge end
    end
    return self.bridge
end

function Restrictions:status()
    local bridge=self:getBridge()
    local runtime=self.api.prison and self.api.prison.session.runtime
    local config=runtime and runtime.config
    local native=bridge and bridge:Diagnostic() or 'restriction_bridge_missing'
    if not config then return native end
    return ('configuredCombat=%s configuredPolice=%s recordsReady=%s %s'):format(
        tostring(config.prisonCombatRestriction),tostring(config.prisonPoliceSuppression),
        tostring(config.recordsReady),native)
end

return Restrictions
