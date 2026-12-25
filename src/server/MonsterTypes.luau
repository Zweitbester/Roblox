--!strict
-- MonsterTypes: gemeinsame Typen der Gegner-Module (T-0027): CombatService (Kern), MonsterAbilities
-- (Fähigkeiten der Wald-Gegner), SpawnService, BossService. Enthält keinen Code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityRules = require(ReplicatedStorage.Shared.AbilityRules)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local ForestRules = require(ReplicatedStorage.Shared.ForestRules)
local MonsterAI = require(ReplicatedStorage.Shared.MonsterAI)
local PathRules = require(ReplicatedStorage.Shared.PathRules)
local RoamRules = require(ReplicatedStorage.Shared.RoamRules)
local ThreatTable = require(ReplicatedStorage.Shared.ThreatTable)

-- Ein Gegner, der gestorben ist (an onDied des Spawns und an den Hook TargetDied).
export type DeathInfo = {
	id: number,
	def: ForestRules.MonsterDef,
	level: number,
	position: Vector3,
	killer: Player?,
	groupId: number?,
	boss: boolean,
}

-- Zusatz für Bosse: Der BossService steuert Verhalten und Schaden.
export type BossHooks = {
	brain: (monsterId: number, now: number) -> (), -- statt der Standard-KI, einmal je Takt
	applyDamage: (hp: number, amount: number, attacker: Player, now: number) -> (number, number), -- (neue LP, angewendet)
	canBeHitBy: (player: Player) -> boolean,
	onDamaged: (applied: number, attacker: Player) -> (),
}

export type Spawn = {
	def: ForestRules.MonsterDef,
	level: number,
	position: Vector3,
	groupId: number?,
	maxHp: number?, -- überschreibt die LP aus der Referenz (Boss)
	scale: number?, -- Größe des Platzhalters (Boss)
	hidden: boolean?, -- Hinterhalt: unsichtbar bis zur Aggro (nur bei Fähigkeit ambush)
	grantsXp: boolean?, -- false: keine Kill-Erfahrung (Boss, Adds)
	boss: BossHooks?,
	onDied: ((info: DeathInfo) -> ())?,
}

-- Modell des Gegners aus dem Kit (T-0051d, MonsterView); fehlt beim Platzhalter.
export type View = {
	headOffset: number, -- Studs von der Mitte des Wurzelteils bis zur Oberkante des Modells
	hitSeconds: number?, -- Trefferzeit im Angriffs-Clip; nil ohne Clip
	corpseSeconds: number, -- Dauer der Leiche; 0 = keine
	hitAt: number?, -- os.clock() des zuletzt angekündigten Schadens
	announcedFor: number?, -- lastStrikeAt der Pause, für die schon angekündigt wurde
}

export type Monster = {
	id: number,
	spec: Spawn,
	layer: number, -- Ebene, in der der Gegner erschienen ist (T-0053)
	def: ForestRules.MonsterDef,
	model: Model,
	root: BasePart,
	humanoid: Humanoid,
	barFill: Frame?,
	view: View?,
	level: number,
	elite: boolean,
	boss: boolean,
	hp: number,
	maxHp: number,
	home: Vector3,
	state: MonsterAI.State,
	ai: MonsterAI.Config,
	threat: ThreatTable.Table,
	lastStrikeAt: number?,
	alive: boolean,
	groupId: number?,
	-- Statuswirkungen (Skills)
	slowFactor: number,
	slowUntil: number,
	rootUntil: number,
	markBonus: number,
	markUntil: number,
	-- Fähigkeiten
	abilityStates: { [string]: AbilityRules.State },
	cast: AbilityRules.Cast?,
	castAbility: ForestRules.Ability?,
	castPosition: Vector3?, -- bei Beginn festgelegter Ort (Sprung, Markierung, Zone)
	castDirection: Vector3?, -- bei Beginn festgelegte Richtung (Ansturm)
	castTarget: Player?,
	cancelTelegraph: (() -> ())?,
	busyUntil: number, -- Fähigkeit läuft (Ansturm, Sprung): kein Takt-Angriff
	hidden: boolean,
	ambushArmed: boolean,
	fledOnce: boolean,
	fleeUntil: number,
	shieldHp: number,
	shieldUntil: number,
	-- Wege (T-0062, MonsterMovement)
	nav: PathRules.State,
	roam: RoamRules.State,
	roamTarget: Vector3?,
	evading: boolean, -- hat aufgegeben und läuft heim: nicht treffbar
	gaveUpUserId: number?, -- zuletzt unerreichbares Ziel
	gaveUpUntil: number,
}

-- Was die Fähigkeiten vom CombatService brauchen.
export type Host = {
	derived: DerivedStats.Config,
	combat: CombatRules.Config,
	encounters: any, -- data/balance/encounters.json
	random: () -> number, -- [0, 1)
	nowSeconds: () -> number, -- Serverzeit (os.clock)
	playersWithin: (center: Vector3, radius: number) -> { Player },
	playerRoot: (player: Player) -> BasePart?,
	-- Schaden an einem Spieler: weaponDamage = Rohschaden W; guaranteed: Treffer immer (angekündigt).
	hurtPlayer: (
		monster: Monster,
		player: Player,
		weaponDamage: number,
		guaranteed: boolean
	) -> number,
	applySlow: (player: Player, factor: number, seconds: number) -> (),
	applyHealCurse: (player: Player, factor: number, seconds: number) -> (),
	healingFactor: (player: Player) -> number,
	lineOfSight: (from: Vector3, to: Vector3) -> boolean,
	wallDistance: (origin: Vector3, direction: Vector3, length: number) -> number?,
	groundHeight: (x: number, z: number) -> number,
	monsters: () -> { Monster },
	healMonster: (monster: Monster, amount: number) -> (),
	emit: (eventName: string, data: { [string]: any }) -> (),
}

return {}
