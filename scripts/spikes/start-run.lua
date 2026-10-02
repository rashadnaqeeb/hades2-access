-- From the Crossroads (Hub_PreRun): start an Underworld run as the exit door does.
-- Ids are for game version 1.143476: 420947 is the run exit door.
thread(UseEscapeDoor, MapState.ActiveObstacles[420947], { StartingBiome = "F", DashTarget = 588632, AltarId = 589766 })
return "starting a run"
