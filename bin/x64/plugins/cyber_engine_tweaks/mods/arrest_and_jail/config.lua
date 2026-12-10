-- Native Settings / CET persist overrides for exposed fields in settings.json.
return {
    severeArrestEnabled = false, -- Enable after placing and checking the separate confinement cell.
    severeHandcuffsEnabled = true, -- Saved restraint policy 1; old sentences remain unchanged.
    prisonCombatRestriction = false, -- Optional combat restrictions while confined.
    prisonPoliceSuppression = false, -- Independent named police lock while confined.
    custodyEnabled = false, -- Optional property storage on admission; release returns held items.
    finePerStar = 1000,
    secondsPerStar = 60,       -- Active, unpaused real seconds.
    gameHoursPerStar = 6,     -- Minimum world time served, including when skipped.
    blindfoldRange = 4.0,
    officerDistance = 15,
    knockdownArrest = true,
    knockdownDistance = 5,
    policeControlAI = false, -- Optional police warning and melee-control behaviour.
    policeApproachDistance = 20,
    policeWarningSeconds = 8, -- One aim/hold warning window per eligible pursuit; 0 disables warnings.
    policeCommandSeconds = 4,
    policeRetrySeconds = 6,
    -- Set offenderProfiles here only to override the native admission profiles.
    cellRadius = 8,
    transferTimeout = 12,
    policeTimeout = 12, -- Observe acknowledgement; at most five clear requests, one second apart.
    pollInterval = 0.25,
    interactionDistance = 1.25,
}
