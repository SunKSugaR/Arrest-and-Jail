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

return Profiles
