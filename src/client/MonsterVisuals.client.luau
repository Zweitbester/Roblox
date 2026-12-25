--!strict
-- MonsterVisuals: startet die Gegner-Modelle und ihre Animationen (Client.MonsterViews, T-0051d) und die
-- Lebensleisten (Client.MonsterBars, T-0062).

local MonsterBars = require(script.Parent.MonsterBars)
local MonsterViews = require(script.Parent.MonsterViews)

task.spawn(MonsterBars.start)
MonsterViews.start()
