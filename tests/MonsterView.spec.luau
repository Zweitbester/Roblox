--!strict
-- Tests für ServerScriptService.Server.MonsterView (T-0051d): Wurzelteil, Ankündigung, Leiche.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Expect = require(script.Parent.Expect)
local MonsterView = require(ServerScriptService.Server.MonsterView)

local tests: { [string]: () -> () } = {}

local TICK = 0.25

-- Nur die Felder, die MonsterView anfasst.
local function fakeMonster(monsterId: string, sizeFactor: number): any
	MonsterView.start()
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3, 5, 3)
	root.Parent = model
	model:SetAttribute("CombatId", 7)
	return {
		model = model,
		root = root,
		view = MonsterView.attach(model, root, monsterId, sizeFactor),
		ai = { attackIntervalSeconds = 1.5 },
		lastStrikeAt = nil,
	}
end

tests["attach: Wurzelteil unsichtbar, Kopfhöhe nach Modell und Elite-Faktor"] = function()
	local monster = fakeMonster("hornkeiler", 1.25)
	assert(monster.view, "Modell vorhanden")
	Expect.equal(monster.root.Transparency, 1)
	Expect.equal(monster.root.Size, Vector3.new(3, 5, 3), "Trefferkörper unverändert")
	Expect.equal(monster.model:GetAttribute("Visual"), "Hornkeiler")
	Expect.equal(monster.model:GetAttribute("VisualScale"), 1.25)
	local template = MonsterView.template("Hornkeiler")
	assert(template, "Kit-Modell")
	local mesh = template:FindFirstChildWhichIsA("MeshPart", true) :: MeshPart
	local top = mesh.Position.Y + mesh.Size.Y / 2 - template:GetPivot().Position.Y
	Expect.near(monster.view.headOffset, top * 1.25 - 2.5, 1e-3)
	monster.model:Destroy()
end

tests["attach: ohne Eintrag bleibt der Platzhalter"] = function()
	local monster = fakeMonster("dummy", 1)
	Expect.isNil(monster.view)
	Expect.equal(monster.root.Transparency, 0)
	Expect.isNil(monster.model:GetAttribute("Visual"))
	MonsterView.announce(monster, 1)
	MonsterView.setTarget(monster, 1)
	Expect.isNil(monster.model:GetAttribute("AttackHitAt"), "keine Attribute")
	Expect.equal(MonsterView.toCorpse(monster), false, "keine Leiche")
	monster.model:Destroy()
end

tests["Angriff: Ankündigung im Takt, Abbruch löscht sie"] = function()
	local monster = fakeMonster("dornenhase", 1)
	MonsterView.announceCast(monster, 0.6, TICK)
	local hitAt = monster.model:GetAttribute("AttackHitAt")
	assert(type(hitAt) == "number", "Attribut fehlt")
	Expect.near(hitAt - Workspace:GetServerTimeNow(), 0.75, 0.05, "Vorwarnung 0,6 s, Takt 0,25 s")
	Expect.truthy(MonsterView.isAttacking(monster))
	MonsterView.cancelAttack(monster)
	Expect.isNil(monster.model:GetAttribute("AttackHitAt"))
	Expect.equal(MonsterView.isAttacking(monster), false)
	monster.model:Destroy()
end

tests["Basisschlag: einmal vorhergesagt, beim Treffer nicht erneut gemeldet"] = function()
	local monster = fakeMonster("grauwolf", 1)
	local now = os.clock()
	monster.lastStrikeAt = now - 1
	MonsterView.anticipateStrike(monster, now, TICK)
	local announced = monster.model:GetAttribute("AttackHitAt")
	Expect.truthy(announced, "angekündigt")
	MonsterView.anticipateStrike(monster, now + TICK, TICK)
	MonsterView.strike(monster, now + 0.5, TICK)
	Expect.equal(monster.model:GetAttribute("AttackHitAt"), announced, "nur eine Meldung")
	MonsterView.strike(monster, now + 5, TICK)
	Expect.truthy(monster.model:GetAttribute("AttackHitAt") ~= announced, "später Schlag: neu")
	monster.model:Destroy()
end

tests["Leiche: nicht anvisierbar und ohne Kollision"] = function()
	local monster = fakeMonster("sporling", 1)
	MonsterView.setTarget(monster, 42)
	monster.model.Parent = ReplicatedStorage
	Expect.equal(MonsterView.toCorpse(monster), true)
	Expect.isNil(monster.model:GetAttribute("CombatId"), "kein Ziel mehr")
	Expect.isNil(monster.model:GetAttribute("Target"))
	Expect.equal(monster.model:GetAttribute("Died"), true)
	Expect.equal(monster.root.CanCollide, false)
	Expect.equal(monster.root.CanQuery, false)
	Expect.equal(monster.root.Anchored, true)
	monster.model:Destroy()
end

return tests
