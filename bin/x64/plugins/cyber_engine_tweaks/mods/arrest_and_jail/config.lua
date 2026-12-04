-- Native Settings / CET persist overrides for exposed fields in settings.json.
return {
    custodyEnabled = false, -- Explicit test-save opt-in until native persistence is verified.
    finePerStar = 1000,
    secondsPerStar = 60,       -- Active, unpaused real seconds.
    gameHoursPerStar = 6,     -- Minimum world time served, including when skipped.
    officerDistance = 15,
    knockdownArrest = true,
    knockdownDistance = 5,
    policeControlAI = false, -- Opt-in until the native command is verified in game.
    policeApproachDistance = 20,
    policeWarningSeconds = 8, -- One aim/hold warning window per eligible pursuit; 0 disables warnings.
    policeCommandSeconds = 4,
    policeRetrySeconds = 6,
    offenderProfiles = require('modules/profiles').defaults,
    cellRadius = 8,
    transferTimeout = 12,
    policeTimeout = 12, -- Observe acknowledgement; at most five clear requests, one second apart.
    pollInterval = 0.25,
    interactionDistance = 1.25,
}
