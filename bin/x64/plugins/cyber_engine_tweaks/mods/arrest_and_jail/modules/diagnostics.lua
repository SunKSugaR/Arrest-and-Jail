local L = require('modules/localization')
-- Explicit, read-only export. No TweakDB mutation, inventory transfer or AI commands.
local Diagnostics={}
local function id(record) return record and tostring(record:GetID()) or nil end
function Diagnostics.collect(api)
    local report={schema=3,version='0.8.1',stars=api:stars(),
        knockedDown=api:isKnockedDown(),officerWithin5m=api:arrestOfficerNearby(5),
        nearby={},heatPools={},registered={},errors={}}
    if api.trace then
        report.recentEvents=api.trace.history
        report.settings={policeControlAI=api.trace.config.policeControlAI,knockdownArrest=api.trace.config.knockdownArrest}
    end
    local function attempt(label, fn)
        local ok,err=pcall(fn)
        if not ok then report.errors[#report.errors+1]=label..': '..tostring(err) end
    end
    attempt('escapeDoor',function()
        local runtime=api.prison and api.prison.session.runtime
        local prison=runtime and runtime.facility
        local state=api:readState()
        report.escapeDoor={phase=state.phase,remaining=state.remaining,facility=state.facilityId,
            blindfolded=api:fact('blindfolded'), escapeCase=api:fact('escapeCase'),
            confinementCompleted=api:fact('confinementCompleted'),offer=api:fact('escapeHack'),
            severeEnabled=api.config.severeArrestEnabled,ready=prison and prison.ready or false}
        if prison and prison.probe and prison.owner then
            report.escapeDoor.scanner=prison.probe:EscapeDiagnostic(prison.owner.doorID)
        end
    end)
    attempt('policeAI',function()
        local bridge=api:policeBridge()
        report.policeAI=bridge and bridge:Diagnostic() or 'service unavailable'
    end)
    attempt('registry',function()
        local registry=PreventionSystem.GetAgentRegistry(Game.GetPlayer():GetGame())
        for _,agent in ipairs(registry:GetNPCList()) do
            local npc=agent.unit
            report.registered[#report.registered+1]={record=npc and id(npc:GetRecord()) or nil,
                spawnedType=tostring(agent.spawnedType),quest=agent.isQuestNPC,fallback=agent.spawnedAsFallback,
                npcType=npc and tostring(npc:GetNPCType()) or nil,
                archetype=npc and id(npc:GetRecord():ArchetypeData()) or nil,
                policeGroup=npc and npc:IsCharacterPolice() or false,
                maxTac=npc and registry:IsPreventionMaxTac(npc) or false}
        end
    end)
    attempt('nearby',function()
        for _,npc in ipairs(Game.GetPlayer():GetNPCsAroundObject(30)) do
            local record=npc:GetRecord()
            report.nearby[#report.nearby+1]={record=id(record),
                npcType=tostring(npc:GetNPCType()),police=npc:IsCharacterPolice(),
                prevention=npc:IsPrevention(),dead=npc:IsDeadNoStatPool(),incapacitated=npc:IsIncapacitated(),
                reactionGroup=AIActionHelper.GetReactionPresetGroup(npc),
                archetype=id(record:ArchetypeData())}
        end
    end)
    attempt('heatPools',function()
        for _,heat in ipairs(TweakDB:GetRecords('gamedataPreventionHeatData_Record')) do
            local row={record=id(heat),units={},vehicles={}}
            for i=0,heat:GetUnitRecordsPoolCount()-1 do
                local pool=heat:GetUnitRecordsPoolItem(i)
                local record=pool:CharacterRecord()
                local reaction=record and record:ReactionPreset()
                row.units[#row.units+1]={pool=id(pool),character=id(record),weight=pool:Weight(),
                    reactionGroup=reaction and reaction:ReactionGroup() or '',
                    archetype=record and id(record:ArchetypeData()) or nil}
            end
            for i=0,heat:GetVehicleRecordPoolCount()-1 do
                local pool=heat:GetVehicleRecordPoolItem(i)
                row.vehicles[#row.vehicles+1]={pool=id(pool),vehicle=id(pool:VehicleRecord()),weight=pool:Weight()}
            end
            report.heatPools[#report.heatPools+1]=row
        end
    end)
    report.coverage='Live registry plus nearby units and heat pools; only observed records. Human melee command execution and nonhuman support require runtime verification.'
    return report
end
function Diagnostics.export(api)
    local allowed,reason=api:canAct()
    if not allowed then return api:notify(reason) end
    local report=Diagnostics.collect(api)
    local file,err=io.open('police-audit.json','w');assert(file,err)
    local written,writeErr=file:write(json.encode(report))
    local closed,closeErr=file:close();assert(written,writeErr);assert(closed,closeErr)
    api:notify(L("AAJ-UI-099",#report.heatPools,#report.nearby,#report.errors))
end
return Diagnostics
