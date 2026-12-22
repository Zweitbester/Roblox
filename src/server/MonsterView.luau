--!strict
-- MonsterView: Server-Seite der Gegner-Modelle (T-0051d). Das Modell und seine Animationen baut jeder Client
-- selbst (Client.MonsterViews); der Server hält nur das unsichtbare Wurzelteil und meldet über Attribute am
-- Gegner-Modell, was zu sehen sein soll:
--  Visual (Name in Kit.enemies), VisualScale, HeadOffset (Studs von der Mitte des Wurzelteils bis zum Kopf),
--  AttackHitAt (Serverzeit des Schadens), Target (UserId des Ziels), Hidden (Hinterhalt), Died (Leiche).
-- Fehlen Daten oder Kit-Modell, bleibt der Platzhalter sichtbar und keines dieser Attribute entsteht.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MonsterVisualRules = require(ReplicatedStorage.Shared.MonsterVisualRules)
local MonsterTypes = require(script.Parent.MonsterTypes)

type Monster = MonsterTypes.Monster

local LOG_PREFIX = "[MonsterView]"
local HIT_ATTRIBUTE = "AttackHitAt"
local TARGET_ATTRIBUTE = "Target"
local DIED_ATTRIBUTE = "Died"
local ID_ATTRIBUTE = "CombatId"
local BAR_NAME = "HealthBar"
local REVEAL_NAME = "RevealHighlight"

local MonsterView = {}

local config: MonsterVisualRules.Config? = nil

-- Lädt monsterVisuals.json. Fehlerhafte Daten: Warnung, alle Gegner bleiben Platzhalter.
-- Mehrfacher Aufruf ist erlaubt (Tests).
function MonsterView.start(): ()
	if config ~= nil then
		return
	end
	local module = ReplicatedStorage:WaitForChild("Data")
		:WaitForChild("world")
		:WaitForChild("monsterVisuals") :: ModuleScript
	local loaded, message = MonsterVisualRules.load(require(module) :: any)
	if loaded == nil then
		warn(string.format("%s %s; Gegner bleiben Platzhalter.", LOG_PREFIX, tostring(message)))
		return
	end
	config = loaded
	local incomplete: { string } = {}
	for id, visual in loaded.visuals do
		local missing = MonsterVisualRules.missingClips(visual)
		if #missing > 0 then
			table.insert(incomplete, string.format("%s (%s)", id, table.concat(missing, ", ")))
		end
	end
	if #incomplete > 0 then
		table.sort(incomplete)
		warn(
			string.format(
				"%s Animationen ohne Asset-ID: %s",
				LOG_PREFIX,
				table.concat(incomplete, "; ")
			)
		)
	end
end

-- Kit-Vorlage nach Name; nil, wenn sie fehlt.
function MonsterView.template(name: string): Model?
	local kit = ReplicatedStorage:FindFirstChild("Kit")
	local folder = if kit then kit:FindFirstChild("enemies") else nil
	local template = if folder then folder:FindFirstChild(name) else nil
	return if template and template:IsA("Model") then template else nil
end

-- Höhe der Modell-Oberkante über dem Pivot (Boden) in Studs, ohne Skalierung.
local function heightOf(template: Model): number?
	local mesh = template:FindFirstChildWhichIsA("BasePart", true)
	if mesh == nil then
		return nil
	end
	return mesh.Position.Y + mesh.Size.Y / 2 - template:GetPivot().Position.Y
end

-- Macht das Wurzelteil unsichtbar und beschreibt das Modell in Attributen. sizeFactor: Elite-Vergrößerung.
-- Rückgabe: nil, wenn es für die Art kein Modell gibt (Platzhalter bleibt).
function MonsterView.attach(
	model: Model,
	root: BasePart,
	monsterId: string,
	sizeFactor: number
): MonsterTypes.View?
	local loaded = config
	local visual = if loaded then loaded.visuals[monsterId] else nil
	if loaded == nil or visual == nil then
		return nil
	end
	local template = MonsterView.template(visual.model)
	local height = if template then heightOf(template) else nil
	if height == nil then
		return nil
	end
	local scale = visual.scale * sizeFactor
	local headOffset = height * scale - root.Size.Y / 2
	root.Transparency = 1
	root.CastShadow = false
	model:SetAttribute("Visual", visual.model)
	model:SetAttribute("VisualScale", scale)
	model:SetAttribute("HeadOffset", headOffset)
	local attack = visual.clips.angreifen
	return {
		headOffset = headOffset,
		hitSeconds = if attack.id ~= nil then attack.hitSeconds else nil,
		corpseSeconds = MonsterVisualRules.corpseSeconds(visual, loaded.settings),
		hitAt = nil,
		announcedFor = nil,
	}
end

-- Kündigt an: In `seconds` trifft der Schaden (0 = jetzt). Der Client legt „Hit“ auf diesen Zeitpunkt.
function MonsterView.announce(monster: Monster, seconds: number): ()
	local view = monster.view
	if view == nil or view.hitSeconds == nil then
		return
	end
	view.hitAt = os.clock() + seconds
	monster.model:SetAttribute(HIT_ATTRIBUTE, Workspace:GetServerTimeNow() + seconds)
end

-- Fähigkeit mit Vorwarnung: Der CombatService wirkt sie im ersten Takt nach Ablauf.
function MonsterView.announceCast(monster: Monster, windup: number, tick: number): ()
	MonsterView.announce(monster, MonsterVisualRules.atTick(windup, tick))
end

-- Steht ein angekündigter Schlag noch aus?
function MonsterView.isAttacking(monster: Monster): boolean
	local view = monster.view
	return view ~= nil and view.hitAt ~= nil and view.hitAt > os.clock()
end

-- Angekündigter Schlag fällt aus (unterbrochen, Flucht, Rückkehr, Phasenwechsel).
function MonsterView.cancelAttack(monster: Monster): ()
	if MonsterView.isAttacking(monster) then
		(monster.view :: MonsterTypes.View).hitAt = nil
		monster.model:SetAttribute(HIT_ATTRIBUTE, nil)
	end
end

-- Basisschlag aus der laufenden Pause vorhersagen (höchstens einmal je Pause).
function MonsterView.anticipateStrike(monster: Monster, now: number, tick: number): ()
	local view = monster.view
	local last = monster.lastStrikeAt
	if view == nil or view.hitSeconds == nil or last == nil or view.announcedFor == last then
		return
	end
	local seconds = MonsterVisualRules.anticipate(
		now - last,
		monster.ai.attackIntervalSeconds,
		view.hitSeconds,
		tick
	)
	if seconds then
		view.announcedFor = last
		MonsterView.announce(monster, seconds)
	end
end

-- Basisschlag trifft jetzt: nur melden, wenn er nicht schon passend angekündigt war.
function MonsterView.strike(monster: Monster, now: number, tick: number): ()
	local view = monster.view
	if view == nil then
		return
	end
	local hitAt = view.hitAt
	if hitAt == nil or math.abs(hitAt - now) > tick then
		MonsterView.announce(monster, 0)
	end
end

-- Wen der Gegner ansieht (nil = niemanden).
function MonsterView.setTarget(monster: Monster, userId: number?): ()
	if monster.view ~= nil and monster.model:GetAttribute(TARGET_ATTRIBUTE) ~= userId then
		monster.model:SetAttribute(TARGET_ATTRIBUTE, userId)
	end
end

-- Nach dem Tod: Das Modell bleibt als Leiche liegen (nicht anvisierbar, ohne Kollision) und verschwindet
-- von selbst. Für Regeln, Beute und Respawn ist der Gegner da schon weg. false: Aufrufer entfernt es sofort.
function MonsterView.toCorpse(monster: Monster): boolean
	local view = monster.view
	if view == nil or view.corpseSeconds <= 0 then
		return false
	end
	local model = monster.model
	local root = monster.root
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	for _, name in { BAR_NAME, REVEAL_NAME } do
		local child = model:FindFirstChild(name)
		if child then
			child:Destroy()
		end
	end
	model:SetAttribute(ID_ATTRIBUTE, nil)
	model:SetAttribute(TARGET_ATTRIBUTE, nil)
	model:SetAttribute(DIED_ATTRIBUTE, true)
	task.delay(view.corpseSeconds, function()
		model:Destroy()
	end)
	return true
end

return MonsterView
