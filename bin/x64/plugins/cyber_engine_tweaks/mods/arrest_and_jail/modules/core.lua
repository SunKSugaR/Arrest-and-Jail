local L = require('modules/localization')
-- Pure Lua domain logic. The adapter owns all game, persistence and UI calls.
local Core = {}
Core.__index = Core
local Profiles = require('modules/profiles')
local Layout = require('modules/layout')

function Core.validPosition(p)
    if type(p) ~= 'table' then return false end
    for _, key in ipairs({'x', 'y', 'z', 'yaw'}) do
        local n = p[key]
        if type(n) ~= 'number' or n ~= n or math.abs(n) > 1000000 then return false end
    end
    return true
end

function Core.distance(a, b)
    return math.sqrt((a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2)
end

function Core.new(api, config)
    return setmetatable({api = api, config = config, pending = nil, fraction = 0}, Core)
end

function Core:reset()
    -- Called on every load/detach; facts, money and positions come from THAT save.
    self.pending, self.fraction, self.releaseAttempted, self.readyNotified = nil, 0, false, false
    self.knockdownAccepted = false
    self.escapePosition,self.heatRetry=nil,0
end

function Core:message(text) self.api:notify(text) end

function Core:requestPoliceClear(p)
    p.transfer = p.transfer or NewObject('AAJArrestTransfer')
    p.transfer:RecordClear()
    self.api:clearWanted()
end

function Core:surrender(automatic)
    if self.api.prison and self.api.prison.visitPending then return self:message(L("AAJ-UI-028")) end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self:message(L("AAJ-UI-029")) end
    if self.pending or self.api:readState().phase ~= 0 then
        return self:message(L("AAJ-UI-030"))
    end
    local case=self.api:readState().escapeCase or 0
    if case==0 and self.api.custody and self.api.custody:pending() then return self:message(L("AAJ-UI-031")) end
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    local stars = self.api:stars()
    local policy, problem = Profiles.forPursuit(self.config, stars, case)
    if not policy then
        if not automatic then self:message(problem) end
        return
    end
    local jail, release, prison = self.api:locations(policy.facilityId)
    if not Core.validPosition(jail) then return self:message(L("AAJ-UI-032")) end
    if release ~= nil and not Core.validPosition(release) then return self:message(L("AAJ-UI-033")) end
    local warningOfficer = self.api.warningOfficerNearby and self.api:warningOfficerNearby()
    if not automatic and not warningOfficer and not self.api:officerNearby(self.config.officerDistance) then
        return self:message(L("AAJ-UI-034",self.config.officerDistance))
    end
    local origin = self.api:position()
    self.pending = {
        kind = 'police', elapsed = 0, stars = stars, jail = jail,
        origin = origin, release = release or origin, prison = prison, policy = policy,
        automatic = automatic == true,
    }
    -- Persist the accepted snapshot BEFORE clearing heat. No item or money mutation here.
    if self.api.saveArrest then
        local ok,err=pcall(function() self.api:saveArrest(self.pending) end)
        if not ok then self.pending=nil; error(err) end
    end
    self.knockdownAccepted = automatic == true
    if self.api.onArrestAccepted then self.api:onArrestAccepted() end
    self:requestPoliceClear(self.pending)
    self:message(automatic and L("AAJ-UI-035") or L("AAJ-UI-036"))
end

function Core:pollArrest()
    if not self.config.knockdownArrest or not self.api.isKnockedDown then self.arrestStatus=L("AAJ-UI-037");return end
    local allowed,reason=self.api:canAct()
    if not allowed then self.arrestStatus=reason;return end
    local down = self.api:isKnockedDown()
    if not down then self.knockdownAccepted=false; self.arrestStatus=L("AAJ-UI-038");return end
    if self.knockdownAccepted or self.pending or self.api:readState().phase~=0 then self.arrestStatus=L("AAJ-UI-039");return end
    if self.api:stars()<1 then self.arrestStatus=L("AAJ-UI-040");return end
    local profile,problem=Profiles.forPursuit(self.config,self.api:stars(),self.api:readState().escapeCase)
    if not profile then self.arrestStatus=problem;return end
    if not self.api:arrestOfficerNearby(self.config.knockdownDistance) then self.arrestStatus=L("AAJ-UI-041");return end
    self:surrender(true)
    self.arrestStatus=self.pending and L("AAJ-UI-042") or self.api.message or L("AAJ-UI-043")
end

function Core:cancelArrest(returnRequested)
    -- A staged transfer has left the arrest position, but has not committed a
    -- sentence. Roll it back on every cancellation path, including reloads.
    if not returnRequested and self.pending and self.pending.staged and Core.validPosition(self.pending.origin)
        and Core.distance(self.api:position(),self.pending.origin)>2 then
        self.api:returnArrestOrigin(self.pending)
    end
    if self.api.custody then
        if (self.api:readState().escapeCase or 0)==0 then self.api.custody:abort()
        else self.api.custody:endRecaptureAttempt() end
    end
    if self.api:readState().phase==3 then self.api:clearState() end
    self.pending=nil
end

function Core:directJail(stars)
    local case=self.api:readState().escapeCase or 0
    if case>0 then return self:message(case>=3 and L("AAJ-UI-280") or L("AAJ-UI-278")) end
    if self.api.prison and self.api.prison.visitPending then return self:message(L("AAJ-UI-028")) end
    stars=stars or 1
    local policy,problem=Profiles.resolve(self.config,stars,true)
    if not policy then return self:message(problem) end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self:message(L("AAJ-UI-029")) end
    if self.pending or self.api:readState().phase ~= 0 then
        return self:message(L("AAJ-UI-044"))
    end
    if self.api.custody and self.api.custody:pending() then return self:message(L("AAJ-UI-045")) end
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    local jail, release, prison = self.api:locations(policy.facilityId)
    if not Core.validPosition(jail) then return self:message(L("AAJ-UI-046")) end
    if release ~= nil and not Core.validPosition(release) then return self:message(L("AAJ-UI-033")) end
    if prison and not self.api:prisonReady(policy.facilityId,prison.roomOrigin,jail)
        and not (self.api.canPreparePrison and self.api:canPreparePrison(policy.facilityId,prison.roomOrigin)) then
        return self:message(L("AAJ-UI-047"))
    end
    local origin = self.api:position()
    self.pending = {kind='police', elapsed=0, stars=stars, jail=jail,
        origin=origin, release=release or origin, prison=prison, testFree=true,
        policy=policy}
    if self.api.saveArrest then
        local ok,err=pcall(self.api.saveArrest,self.api,self.pending)
        if not ok then self.pending=nil;error(err) end
    end
    -- No officer or heat requirement; outstanding pursuit must still end before transfer.
    local starsNow=self.api:stars()
    local fixed=prison and self.api.canPreparePrison and self.api:canPreparePrison(policy.facilityId,prison.roomOrigin)
    if starsNow==0 and not fixed and (not prison or self.api:prisonReady(policy.facilityId,prison.roomOrigin,jail)) then
        if not self.api:enterCell(self.pending) then
            self:cancelArrest()
            return self:message(L("AAJ-UI-079"))
        end
    elseif starsNow>0 then
        self:requestPoliceClear(self.pending)
    end
    self:message(L("AAJ-UI-048",stars))
end

function Core:startRelease(emergency)
    if self.pending and not emergency then return self:message(L("AAJ-UI-049")) end
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    local state = self.api:readState()
    if state.phase == 3 then
        if not emergency then return self:message(L("AAJ-UI-050")) end
        local returned = false
        if self.api.restoreArrest then
            local accepted = self.api:restoreArrest(state)
            if accepted and Core.validPosition(accepted.origin)
                and not (self.api.isKnockedDown and self.api:isKnockedDown()) then
                returned = self.api:returnArrestOrigin(accepted)
            end
        end
        self:cancelArrest(returned)
        return self:message(L("AAJ-UI-051"))
    end
    if state.phase == 0 then
        if emergency and (state.escapeCase or 0)>0 then
            if state.escapeCase>=3 and self.api.collectPrisonGear and not self.api:collectPrisonGear() then
                self.api:setFact('gearRecovery',1)
            end
            self.api:setFact('escapeCase',0)
            if self.api.custody and self.api.custody:pending() then return self.api.custody:retry() end
            return self:message(L("AAJ-UI-081"))
        end
        if emergency and self.api.custody and self.api.custody:pending() then return self.api.custody:retry() end
        if emergency and self.pending and self.pending.origin then
            self.api:teleport(self.pending.origin)
            self.pending = nil
            return self:message(L("AAJ-UI-052"))
        end
        return self:message(L("AAJ-UI-053"))
    end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self:message(L("AAJ-UI-029")) end
    if state.prisonMode == 1 and not emergency and state.releaseArrived ~= 1 then
        if not self.api:prisonReady() then return self:message(L("AAJ-UI-054")) end
        if state.remaining > 0 then return self:message(L("AAJ-UI-055")) end
        if state.phase ~= 2 and not (self.api.nativePrison and self.api.prison:isDoorOpen()) and (not Core.validPosition(state.gate)
            or Core.distance(self.api:position(),state.gate) > self.config.interactionDistance) then
            return self:message(L("AAJ-UI-056"))
        end
    end
    if emergency and state.prisonMode == 1 and Core.validPosition(state.returnPoint) then
        state.release = state.returnPoint
    end
    if not Core.validPosition(state.release) then return self:message(L("AAJ-UI-057")) end
    -- Persist release intent BEFORE advancing time, making a reload idempotent.
    state.phase = 2
    state.emergency = emergency and 1 or state.emergency
    self.api:writeState(state)
    if emergency and self.api.custody then self.api.custody:abort() end
    if state.releaseArrived == 1 then
        -- Arrival already committed in this save; continue returning anywhere.
    elseif state.prisonMode == 1 and not emergency then
        self.api:openPrisonDoor()
        self:message(self.api.nativePrison and L("AAJ-UI-058") or L("AAJ-UI-059"))
    else
        self.api:teleport(state.release)
    end
    self.pending = {kind = 'release', elapsed = 0}
    self.releaseAttempted = true
end

function Core:interact()
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    local state = self.api:readState()
    if state.prisonMode ~= 1 then return self:startRelease(false) end
    if self.api.nativePrison then return self:message(state.remaining>0 and L("AAJ-UI-060") or L("AAJ-UI-061")) end
    if self.pending then return self:message(L("AAJ-UI-049")) end
    if state.phase == 2 or state.remaining <= 0 then return self:startRelease(false) end
    if not self.api:prisonReady() then return self:message(L("AAJ-UI-062")) end
    if not Core.validPosition(state.bed)
        or Core.distance(self.api:position(),state.bed) > self.config.interactionDistance then
        return self:message(L("AAJ-UI-063"))
    end
    -- World-time target and remaining=0 survive reload without adding hours again.
    self.api:advanceTimeTo(state.releaseTime)
    self.api:writeRemaining(0)
    self.fraction = 0
    self:message(L("AAJ-UI-064"))
end

function Core:completeNativeRest(target)
    local state=self.api:readState()
    if self.pending or state.phase~=1 or state.prisonMode~=1 or state.releaseTime~=target then return false end
    if not self.api:canAct() then return false end
    self.api:advanceTimeTo(target)
    self.api:writeRemaining(0)
    self.fraction=0
    self:message(L("AAJ-UI-065"))
    return true
end

function Core:finishBooking(p)
    local policy = p.policy or assert(Profiles.resolve(self.config,p.stars))
    local escapeCase=self.api:readState().escapeCase or 0
    if policy.custodyPolicy==1 then
        if not self.api.custody then
            self.api:returnArrestOrigin(p);self:cancelArrest(true)
            return self:message(L("AAJ-UI-069"))
        end
        local result,message=self.api.custody:store(escapeCase>0)
        if result<0 then
            self.api:returnArrestOrigin(p);self:cancelArrest(true)
            return self:message(message)
        end
        if result==0 then self.api.custody:notice(message);return end
    end
    local fine = p.testFree and 0 or policy.fine
    local state = {
        phase = 1, remaining = policy.sentenceSeconds,
        releaseTime = self.api:gameTime() + policy.sentenceHours * 3600,
        stars = p.stars, fine = fine, emergency = 0,
        jail = p.jail, release = p.release,
        schema=policy.schema, profileId=policy.profileId, facilityId=policy.facilityId,
        custodyPolicy=policy.custodyPolicy, restraintPolicy=policy.restraintPolicy, escapeCase=0,
        blindfolded=(escapeCase==1 or escapeCase==2) and policy.facilityId==2 and 1 or 0,
    }
    if p.prison then
        state.prisonMode = 1
        state.roomOrigin, state.bed, state.gate = p.prison.roomOrigin, p.prison.bed, p.prison.gate
        state.returnPoint = p.origin
    end
    -- Native booking stages the snapshot before settling the wallet and publishing phase 1.
    local ok,paid=pcall(self.api.commitBooking,self.api,state,p.testFree==true)
    if ok and paid==-2 then self.pending=nil;return end
    if not ok or paid<0 then
        if escapeCase>0 then
            self.api:setFact('escapeCase',escapeCase)
            self.api.custody:endRecaptureAttempt()
        elseif self.api.custody then self.api.custody:abort() end
        self.api:returnArrestOrigin(p)
        self.api:clearState()
        self.pending = nil
        if not ok then error(paid) end
        return self:message(L("AAJ-UI-070"))
    end
    self.pending, self.fraction, self.readyNotified = nil, 0, false
    if p.testFree then return self:message(L("AAJ-UI-071")) end
    local notice=L("AAJ-UI-072",p.stars,fine,paid,fine-paid)
    if state.blindfolded==1 then notice=notice..' '..L("AAJ-UI-281") end
    self:message(notice)
end

function Core:update(dt)
    local allowed = self.api:canAct()
    if not allowed or (self.api.nativeSleep and self.api.nativeSleep:active()) then
        self.escapePosition=nil
        return
    end
    local state = self.api:readState()
    if not self.pending and state.phase==3 and self.api.restoreArrest then
        self.pending = self.api:restoreArrest(state)
        if not self.pending then return self:message(L("AAJ-UI-073")) end
        self.knockdownAccepted = self.pending.automatic
        if self.pending.kind=='police' then self:requestPoliceClear(self.pending) end
    end
    local p = self.pending
    if p then
        p.elapsed = p.elapsed + dt
        if p.kind~='release' and not p.transfer then p.transfer=NewObject('AAJArrestTransfer') end
        local prison=self.api.prison
        if p.prison and prison and prison.world and (p.staged or prison.fixedWorld) then
            local target=p.kind=='booking' and p.jail or (p.staged and prison.world.approach)
            if target and prison.belowLanding(self.api:position(),target) then
                self.api:returnArrestOrigin(p)
                self:cancelArrest(true)
                return self:message(L("AAJ-UI-302"))
            end
        end
        if p.kind == 'police' then
            local pursuit = p.transfer:Pursuit(self.api:stars(), p.stars, p.testFree==true, dt, p.elapsed, self.config.policeTimeout)
            if pursuit=='escalation' then
                self:cancelArrest()
                return self:message(L("AAJ-UI-074"))
            end
            if pursuit=='ready' then
                if self.api.isKnockedDown and self.api:isKnockedDown() then return end
                if self.api.canTransferAfterKnockdown and not self.api:canTransferAfterKnockdown() then return end
                local ready = not p.prison or self.api:prisonReady(p.policy.facilityId,p.prison.roomOrigin,p.jail)
                local fixed = p.prison and prison and prison.fixedWorld or false
                local canStage = not ready and not p.staged and self.api:canStageTransfer(p) or false
                local action = p.transfer:Entry(ready==true, fixed, p.staged==true, canStage, dt)
                if action=='stage' or action=='wait' then
                    if action=='stage' and not self.api:stageTransfer(p) then
                        self:cancelArrest();return self:message(L("AAJ-UI-077"))
                    end
                    self.arrestStatus=p.staged and L("AAJ-UI-075") or L("AAJ-UI-076")
                    if p.transfer:EntryExpired(p.staged==true,self.config.transferTimeout) then
                        self:cancelArrest();self:message(L("AAJ-UI-077"))
                    end
                    return
                end
                if action=='enter' and not self.api:enterCell(p) then
                    self:cancelArrest();self:message(L("AAJ-UI-079"))
                end
            elseif pursuit=='timeout' then
                self:cancelArrest()
                self:message(L("AAJ-UI-078"))
            elseif pursuit=='clear' then
                self:requestPoliceClear(p)
            end
        elseif p.kind == 'booking' then
            local action = p.transfer:Arrival(self.api:bookingArrived(p)==true, dt, self.config.transferTimeout)
            if action=='book' then return self:finishBooking(p) end
            if action=='rollback' then
                self.api:returnArrestOrigin(p)
                self:cancelArrest(true)
                self:message(L("AAJ-UI-079"))
            end
        elseif p.kind == 'release' then
            if state.phase == 0 then self:reset(); return end
            local releaseRadius = state.prisonMode == 1 and state.emergency ~= 1 and .9 or 2
            if state.releaseArrived == 1 or (Core.distance(self.api:position(), state.release) <= releaseRadius
                and (not self.api.nativePrison or state.prisonMode~=1 or state.emergency==1 or self.api.prison:isDoorOpen())) then
                if state.releaseArrived ~= 1 then
                    state.releaseArrived = 1
                    self.api:writeState(state) -- Persist before time or inventory changes.
                end
                -- Release owned weapon restrictions BEFORE custody restores equipment.
                -- This also runs when an unfinished return is resumed from a save.
                if self.api.restrictions then self.api.restrictions:sync(state) end
                if self.api.collectPrisonGear and state.gearCollected~=1 then
                    if self.api:collectPrisonGear() then
                        state.gearCollected=1
                        self.api:writeState(state)
                    end
                end
                if state.emergency ~= 1 then
                    -- Absolute target prevents adding the sentence again after reload/failure.
                    self.api:advanceTimeTo(state.releaseTime)
                end
                if state.custodyPolicy==1 or (self.api.custody and self.api.custody:pending()) then
                    if not self.api.custody then return self:message(L("AAJ-UI-080")) end
                    local done,message=self.api.custody:restore()
                    if not done then self.api.custody:notice(message);return end
                end
                if self.api.collectPrisonGear and state.gearCollected~=1 then
                    return self:message(L("AAJ-UI-284"))
                end
                if state.facilityId==2 and state.prisonMode==1 and state.emergency~=1 and self.api.setFact then
                    self.api:setFact('confinementCompleted',1)
                end
                self.api:clearState()
                self.pending = nil
                self:message(L("AAJ-UI-081"))
                if state.custodyPolicy==1 and self.api.custody.returnNotice then self:message(self.api.custody:returnNotice()) end
            elseif p.elapsed >= self.config.transferTimeout then
                self.pending = nil
                self:message(L("AAJ-UI-082"))
            end
        end
        return
    end
    if state.phase == 2 then
        -- A load resumes release exactly once. A runtime timeout needs a manual retry.
        if not self.releaseAttempted or (self.api.nativePrison and state.prisonMode==1 and state.emergency~=1) then
            self.releaseAttempted = true
            self:startRelease(state.emergency == 1)
        end
        return
    end
    self.releaseAttempted = false
    if state.phase==0 and (state.escapeCase==2 or state.escapeCase==4) then
        local target=state.escapeCase==4 and 5 or 3
        if self.api:stars()>=target then self.api:setFact('escapeCase',state.escapeCase-1)
        else
            self.heatRetry=math.max(0,(self.heatRetry or 0)-dt)
            if self.heatRetry==0 and self.api:startEscapePursuit(target) then self.heatRetry=2 end
        end
        return
    end
    if state.phase ~= 1 then return end
    if state.prisonMode == 1 and not self.api:prisonReady() then self.escapePosition=nil;return end
    if not Core.validPosition(state.jail) then
        return self:message(L("AAJ-UI-083"))
    end
    self.fraction = self.fraction + dt
    if self.fraction >= 1 then
        local elapsed = math.floor(self.fraction)
        self.fraction = self.fraction - elapsed
        state.remaining = math.max(0, state.remaining-elapsed)
        self.api:writeRemaining(state.remaining)
    end
    local escapable=state.profileId==state.facilityId and (state.facilityId==1 or state.facilityId==2)
    if escapable and state.prisonMode==1 and state.blindfolded~=1 and state.remaining>0 and self.api.prison then
        local position=self.api:position()
        local previous=self.escapePosition
        self.escapePosition=position
        if state.breached==1 and previous and self.api.prison:isDoorOpen()
            and Layout.crossedExit(state.roomOrigin,previous,position,state.facilityId) then
            self.api:setFact('escapeCase',state.facilityId==2 and 4 or 2)
            self.api:clearState()
            self:reset()
            return self:message(state.facilityId==2 and L("AAJ-UI-282") or L("AAJ-UI-279"))
        end
    else self.escapePosition=nil end
    -- Soft confinement; never disable player controls or give persistent invulnerability.
    if Core.distance(self.api:position(), state.jail) > self.config.cellRadius then
        self.api:teleport(state.jail)
    end
    if state.remaining <= 0 then
        if state.prisonMode == 1 then
            self.api:advanceTimeTo(state.releaseTime)
            if not self.readyNotified then
                self.readyNotified = true
                self:message(L("AAJ-UI-084"))
            end
            if self.api.nativePrison and self.api.prison:isDoorOpen() then
                self:startRelease(false)
            end
        else
            self:startRelease(false)
        end
    end
end

return Core
