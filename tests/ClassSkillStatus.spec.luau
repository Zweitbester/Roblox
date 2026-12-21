--!strict
-- Tests für die Anzeigeentscheidung der Klassen-Skills (StarterPlayerScripts.Client.ui.ClassSkillStatus, T-0045).

local StarterPlayer = game:GetService("StarterPlayer")

local Expect = require(script.Parent.Expect)
local ClassSkillStatus = require(
	StarterPlayer:WaitForChild("StarterPlayerScripts")
		:WaitForChild("Client")
		:WaitForChild("ui")
		:WaitForChild("ClassSkillStatus") :: ModuleScript
)

local tests: { [string]: () -> () } = {}

local function row(overrides: { [string]: any }): ClassSkillStatus.RowLike
	local base: { [string]: any } = {
		unlockRank = 3,
		classRankReached = false,
		unlocked = false,
		passive = false,
		supported = true,
		assignable = false,
		slot = nil,
	}
	for key, value in overrides do
		base[key] = value
	end
	return base :: any
end

tests["Rang nicht erreicht: ab Rang n"] = function()
	Expect.equal(ClassSkillStatus.kind(row({})), "locked")
end

tests["Rang erreicht, Klasse nicht aktiv"] = function()
	Expect.equal(ClassSkillStatus.kind(row({ classRankReached = true })), "inactive")
end

tests["frei und passiv ohne Rang"] = function()
	Expect.equal(
		ClassSkillStatus.kind(row({ classRankReached = true, unlocked = true, passive = true })),
		"passive"
	)
end

tests["frei mit Rang"] = function()
	Expect.equal(
		ClassSkillStatus.kind(row({ classRankReached = true, unlocked = true, assignable = true })),
		"ranked"
	)
end

tests["Antwortcodes: bekannte und unbekannte"] = function()
	Expect.equal(ClassSkillStatus.answerKey("subLimit"), "skill.answer.subLimit")
	Expect.equal(ClassSkillStatus.answerKey("passive"), "skill.answer.passive")
	Expect.equal(ClassSkillStatus.answerKey("unsupported"), "skill.answer.unsupported")
	Expect.equal(ClassSkillStatus.answerKey("gibtEsNicht"), "skill.answer.unknown")
end

return tests
