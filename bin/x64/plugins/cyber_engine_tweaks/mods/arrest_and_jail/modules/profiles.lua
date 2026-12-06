local L = require('modules/localization')
-- Stable numeric save IDs are never array indexes. Retired IDs must not be reused.
local Profiles = {}
Profiles.defaults = {
    {id=1, name='ordinary', stars={1,2}, facility=1, enabled=true,
        fineScale=1, sentenceScale=1, custody=0, restraint=0},
    {id=2, name='severe', stars={3,4}, facility=2, enabled=true,
        fineScale=1, sentenceScale=1, custody=1, restraint=1},
    {id=3, name='special', stars={5}, facility=3, enabled=false,
        fineScale=1, sentenceScale=1, custody=1, restraint=2},
}

function Profiles.resolve(config, stars, facilityTest)
    local found, ids, mapped = nil, {}, {}
    for _, p in ipairs(config.offenderProfiles or Profiles.defaults) do
        if type(p.id)~='number' or p.id<1 or p.id%1~=0 or ids[p.id] then return nil, L("AAJ-UI-180") end
        ids[p.id]=true
        for _, star in ipairs(p.stars or {}) do
            if type(star)~='number' or star<1 or star>5 or star%1~=0 or mapped[star] then return nil, L("AAJ-UI-181") end
            mapped[star]=true
            if star==stars then found=p end
        end
    end
    if not found then return nil, L("AAJ-UI-182") end
    if not found.enabled then return nil, L("AAJ-UI-183") end
    if found.facility==2 and not config.severeArrestEnabled and not facilityTest then
        return nil, L("AAJ-UI-184")
    end
    -- Explicit capabilities: configuration alone cannot enable an unimplemented service.
    if (found.facility~=1 and found.facility~=2) or (found.custody~=0 and found.custody~=1)
        or (found.restraint~=0 and found.restraint~=1) then return nil, L("AAJ-UI-185") end
    local f,s = found.fineScale or 1, found.sentenceScale or 1
    if type(f)~='number' or type(s)~='number' or f~=f or s~=s or f<0 or s<=0 or f>100 or s>100 then return nil, L("AAJ-UI-186") end
    return {schema=2, profileId=found.id, facilityId=found.facility,
        custodyPolicy=config.custodyEnabled and 1 or found.custody, restraintPolicy=found.restraint, stars=stars,
        fine=math.floor(stars*config.finePerStar*f),
        sentenceSeconds=math.floor(stars*config.secondsPerStar*s),
        sentenceHours=math.floor(stars*config.gameHoursPerStar*s)}
end
function Profiles.forPursuit(config, stars, escapeCase)
    -- A confinement escape awaits special admission even after heat decays.
    if (escapeCase or 0)>=3 then return nil,L("AAJ-UI-280") end
    if (escapeCase or 0)==0 or stars<1 or stars>4 then return Profiles.resolve(config,stars) end
    -- The open case is for an ordinary escape. Its destination is the saved
    -- category's successor even after police heat decays or settings change.
    local rank=math.max(3,stars)
    local policy,reason=Profiles.resolve(config,rank,true)
    if not policy or policy.profileId~=2 or policy.facilityId~=2 or policy.custodyPolicy~=1 then
        return nil,reason or L("AAJ-UI-185")
    end
    policy.stars=stars
    return policy
end
return Profiles
