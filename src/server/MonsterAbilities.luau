--!strict
-- MonsterAbilities: Fähigkeiten der Wald-Gegner (T-0027, design/systems/combat.md, „Fähigkeitsarten“).
-- Ausführung auf dem Server mit Vorwarnung (Telegraph), Treffer erst nach Ablauf an der Position der
-- Spieler zu diesem Zeitpunkt. Zeitregeln: Shared.AbilityRules (getestet); Werte: forestMonsters.json und
-- data/balance/encounters.json (ai). Der CombatService gibt über `Host` Zugriff auf Spieler und Welt.
-- Schaden einer Fähigkeit = damageFactor x MS(Stufe) (Elite x 1,5), nicht mit dem Faktor des Basisschlags
-- multipliziert (combat.md). Nicht umgesetzt: lureToHazards (optional), Hindernisse zerbrechen (breaksProps).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AbilityRules = require(ReplicatedStorage.Shared.AbilityRules)
local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local ForestRules = require(ReplicatedStorage.Shared.ForestRules)
local SkillGeometry = require(ReplicatedStorage.Shared.SkillGeometry)
local MonsterTypes = require(script.Parent.MonsterTypes)
local MonsterView = require(script.Parent.MonsterView)
local Telegraph = require(script.Parent.Telegraph)

type Monster = MonsterTypes.Monster
type Host = MonsterTypes.Host

export type Context = {
	target: Player,
	targetRoot: BasePart,
	distance: number, -- Abstand Körperrand zu Körperrand
}

local NIGHT_START_HOUR = 18
local NIGHT_END_HOUR = 6
local HOURS_PER_DAY = 24
local AMBUSH_ID = "ambush"

local MonsterAbilities = {}

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

local function abilityDamage(host: Host, monster: Monster, factor: number): number
	return DerivedStats.monsterDamage(host.derived, monster.level, monster.elite) * factor
end

local function groundPoint(host: Host, position: Vector3): Vector3
	return Vector3.new(position.X, host.groundHeight(position.X, position.Z), position.Z)
end

-- Zustände für alle auslösbaren Fähigkeiten eines Gegners (Abklingzeit beginnt bei now).
function MonsterAbilities.newStates(
	def: ForestRules.MonsterDef,
	now: number
): { [string]: AbilityRules.State }
	local states: { [string]: AbilityRules.State } = {}
	for _, ability in def.abilities do
		if ForestRules.isCastable(ability.kind) then
			local start = if ability.kind == "reposition"
				then now + (ability.everySeconds or 0)
				else now
			states[ability.id] = AbilityRules.newState(start)
		end
	end
	return states
end

-- Läuft Vorwarnung/Zauber oder führt der Gegner gerade eine Fähigkeit aus (Ansturm)?
function MonsterAbilities.isBusy(monster: Monster, now: number): boolean
	return monster.cast ~= nil or now < monster.busyUntil
end

-- Bricht Vorwarnung und Zauber ab (Tod, Rückkehr, Flucht).
function MonsterAbilities.cancel(monster: Monster): ()
	local cancelTelegraph = monster.cancelTelegraph
	if cancelTelegraph then
		cancelTelegraph()
	end
	monster.cancelTelegraph = nil
	monster.cast = nil
	monster.castAbility = nil
	MonsterView.cancelAttack(monster)
end

-- Unterbrechen (Fußtritt): nur Zauber normaler Gegner. Rückgabe: Id der unterbrochenen Fähigkeit oder nil.
function MonsterAbilities.interrupt(monster: Monster, lockSeconds: number, now: number): string?
	local ability = monster.castAbility
	if ability == nil then
		return nil
	end
	local state = monster.abilityStates[ability.id]
	if state == nil then
		return nil
	end
	if
		AbilityRules.interrupt(
			monster.cast,
			state,
			ForestRules.cooldownOf(ability),
			lockSeconds,
			now
		)
	then
		MonsterAbilities.cancel(monster)
		return ability.id
	end
	return nil
end

-- Nachts nur wirksam, wenn es einen Tag-Nacht-Wechsel gibt (encounters.ai.dayNightCycle).
local function isNight(host: Host): boolean
	if not host.encounters.ai.dayNightCycle then
		return false
	end
	local hour = Lighting.ClockTime % HOURS_PER_DAY
	return hour >= NIGHT_START_HOUR or hour < NIGHT_END_HOUR
end

-- Schlagabstand des Gegners (nachts bei nightActivity kürzer).
function MonsterAbilities.attackInterval(host: Host, monster: Monster): number
	local interval = monster.def.attackIntervalSeconds
	local night = ForestRules.abilityOfKind(monster.def, "nightActivity")
	if night and isNight(host) then
		interval *= night.attackIntervalFactor or 1
	end
	return interval
end

-- Eignung einer Fähigkeit im Moment (Entfernung, Verbündete, Sicht).
local function eligible(
	host: Host,
	monster: Monster,
	ability: ForestRules.Ability,
	ctx: Context
): boolean
	local kind = ability.kind
	local ai = host.encounters.ai
	local origin = monster.root.Position
	local targetPosition = ctx.targetRoot.Position
	if kind == "leap" then
		return ctx.distance > monster.def.attackRange
			and ctx.distance <= ability.rangeStuds
			and host.lineOfSight(origin, targetPosition)
	elseif kind == "reposition" then
		return ctx.distance <= monster.def.attackRange
	elseif kind == "dotZone" or kind == "groundMarker" then
		return ctx.distance <= ability.rangeStuds and host.lineOfSight(origin, targetPosition)
	elseif kind == "healCurse" then
		return ctx.distance <= ability.rangeStuds
			and host.healingFactor(ctx.target) >= 1
			and host.lineOfSight(origin, targetPosition)
	elseif kind == "dive" then
		return ctx.distance <= monster.def.attackRange
	elseif kind == "charge" then
		return ctx.distance > monster.def.attackRange
			and ctx.distance <= ability.lengthStuds
			and host.lineOfSight(origin, targetPosition)
	elseif kind == "healAllies" then
		for _, other in host.monsters() do
			if
				other.alive
				and table.find(ability.targetFamilies, other.def.family) ~= nil
				and other.hp < other.maxHp * ai.healWhenAllyBelowFraction
				and (other.root.Position - origin).Magnitude <= ability.radiusStuds
			then
				return true
			end
		end
		return false
	elseif kind == "shieldAllies" then
		local now = host.nowSeconds()
		for _, other in host.monsters() do
			if
				other ~= monster
				and other.alive
				and other.shieldUntil <= now
				and (other.root.Position - origin).Magnitude <= ability.radiusStuds
			then
				return true
			end
		end
		return false
	end
	return false
end

local function showTelegraph(
	host: Host,
	monster: Monster,
	ability: ForestRules.Ability,
	windup: number
)
	local position = monster.castPosition or monster.root.Position
	local kind = ability.kind
	local cancel: (() -> ())? = nil
	local radius = 0
	if kind == "leap" then
		radius = host.encounters.ai.leapLandRadiusStuds
		cancel = Telegraph.circle(position, radius, windup)
	elseif kind == "dotZone" or kind == "groundMarker" or kind == "dive" then
		radius = ability.radiusStuds
		cancel = Telegraph.circle(position, radius, windup)
	elseif kind == "charge" then
		local direction = monster.castDirection or Vector3.new(0, 0, 1)
		radius = ability.widthStuds
		cancel = Telegraph.line(
			groundPoint(host, monster.root.Position),
			direction,
			ability.lengthStuds,
			ability.widthStuds,
			windup
		)
	elseif kind == "healAllies" or kind == "shieldAllies" then
		radius = ability.radiusStuds
		cancel = Telegraph.circle(groundPoint(host, monster.root.Position), radius, windup)
	elseif kind == AMBUSH_ID then
		radius = monster.def.attackRange
		cancel = Telegraph.circle(groundPoint(host, monster.root.Position), radius, windup)
	end
	monster.cancelTelegraph = cancel
	host.emit("Telegraph", {
		monsterId = monster.id,
		abilityId = ability.id,
		kind = kind,
		position = position,
		radius = radius,
		seconds = windup,
	})
end

-- Treffer an allen Spielern im Kreis (angekündigt: Treffer immer, Rüstung gilt).
local function hitCircle(
	host: Host,
	monster: Monster,
	center: Vector3,
	radius: number,
	weaponDamage: number
): { Player }
	local hit = host.playersWithin(center, radius)
	for _, player in hit do
		host.hurtPlayer(monster, player, weaponDamage, true)
	end
	return hit
end

local function runDotZone(
	host: Host,
	monster: Monster,
	ability: ForestRules.Ability,
	center: Vector3
)
	Telegraph.zone(center, ability.radiusStuds, ability.zoneSeconds)
	local damage = abilityDamage(host, monster, ability.tickDamageFactor)
	task.spawn(function()
		local ticks = math.max(1, math.floor(ability.zoneSeconds / ability.tickSeconds + 0.5))
		for _ = 1, ticks do
			task.wait(ability.tickSeconds)
			hitCircle(host, monster, center, ability.radiusStuds, damage)
		end
	end)
end

local function runCharge(host: Host, monster: Monster, ability: ForestRules.Ability, now: number)
	local direction = monster.castDirection
	if direction == nil then
		return
	end
	local ai = host.encounters.ai
	local step: number = ai.chargeStepSeconds
	local damage = abilityDamage(host, monster, ability.damageFactor)
	monster.busyUntil = now + ability.lengthStuds / ability.speed + step * 4
	task.spawn(function()
		local travelled = 0
		local hitPlayers: { [Player]: boolean } = {}
		local blocked = false
		while travelled < ability.lengthStuds and monster.alive do
			local move = math.min(ability.speed * step, ability.lengthStuds - travelled)
			local wall = host.wallDistance(
				monster.root.Position,
				direction,
				move + ai.chargeWallClearanceStuds
			)
			if wall ~= nil then
				blocked = true
				break
			end
			monster.model:PivotTo(monster.model:GetPivot() + direction * move)
			travelled += move
			for _, player in host.playersWithin(monster.root.Position, ability.widthStuds / 2) do
				if not hitPlayers[player] then
					hitPlayers[player] = true
					host.hurtPlayer(monster, player, damage, true)
				end
			end
			task.wait(step)
		end
		if blocked then
			monster.rootUntil =
				math.max(monster.rootUntil, host.nowSeconds() + ability.selfStunSecondsOnObstacle)
		end
		monster.busyUntil = 0
	end)
end

local function runReposition(
	host: Host,
	monster: Monster,
	ability: ForestRules.Ability,
	ctx: Context
)
	local ai = host.encounters.ai
	local origin = monster.root.Position
	local toTarget = SkillGeometry.direction(origin, ctx.targetRoot.Position)
		or Vector3.new(0, 0, 1)
	local chosen: Vector3? = nil
	for _ = 1, ai.repositionCandidates do
		local side = if host.random() < 0.5 then -1 else 1
		local degrees = ai.repositionAngleDegrees * (0.5 + host.random())
		local direction = SkillGeometry.rotate(toTarget, side * degrees)
		local point = origin + direction * ability.distanceStuds
		if
			flat(point - monster.home).Magnitude
			<= monster.def.leashDistance * ai.leashSafetyFactor
		then
			chosen = point
			local covered =
				not host.lineOfSight(point + Vector3.new(0, 2, 0), ctx.targetRoot.Position)
			if covered or not ability.seekCover then
				break
			end
		end
	end
	if chosen then
		monster.humanoid:MoveTo(chosen)
	end
end

-- Wirkung nach Ablauf von Vorwarnung/Zauberzeit.
local function resolveCast(host: Host, monster: Monster, now: number)
	local ability = monster.castAbility
	if ability == nil then
		monster.cast = nil
		return
	end
	local position = monster.castPosition or monster.root.Position
	local target = monster.castTarget
	monster.cast = nil
	monster.castAbility = nil
	monster.cancelTelegraph = nil
	local state = monster.abilityStates[ability.id]
	if state then
		AbilityRules.resolve(state, ForestRules.cooldownOf(ability), now)
	end
	if not monster.alive then
		return
	end

	local kind = ability.kind
	if kind == "leap" then
		local landing = Vector3.new(position.X, position.Y + monster.root.Size.Y / 2, position.Z)
		monster.model:PivotTo(CFrame.new(landing))
		hitCircle(
			host,
			monster,
			position,
			host.encounters.ai.leapLandRadiusStuds,
			abilityDamage(host, monster, ability.damageFactor)
		)
	elseif kind == "dotZone" then
		runDotZone(host, monster, ability, position)
	elseif kind == "healAllies" then
		for _, other in host.monsters() do
			if
				other.alive
				and table.find(ability.targetFamilies, other.def.family) ~= nil
				and (other.root.Position - monster.root.Position).Magnitude
					<= ability.radiusStuds
			then
				host.healMonster(other, other.maxHp * ability.healFractionOfMaxHp)
			end
		end
	elseif kind == "charge" then
		runCharge(host, monster, ability, now)
	elseif kind == "groundMarker" then
		local hit = hitCircle(
			host,
			monster,
			position,
			ability.radiusStuds,
			abilityDamage(host, monster, ability.damageFactor)
		)
		for _, player in hit do
			host.applySlow(player, ability.slowFactor, ability.slowSeconds)
		end
	elseif kind == "healCurse" then
		local root = if target then host.playerRoot(target) else nil
		if
			target
			and root
			and flat(root.Position - monster.root.Position).Magnitude
				<= ability.rangeStuds + host.combat.basicAttack.rangeToleranceStuds
		then
			host.applyHealCurse(target, ability.healingFactor, ability.seconds)
		end
	elseif kind == "dive" then
		hitCircle(
			host,
			monster,
			position,
			ability.radiusStuds,
			abilityDamage(host, monster, ability.damageFactor)
		)
	elseif kind == "shieldAllies" then
		for _, other in host.monsters() do
			if
				other ~= monster
				and other.alive
				and (other.root.Position - monster.root.Position).Magnitude
					<= ability.radiusStuds
			then
				other.shieldHp = other.maxHp * ability.shieldFractionOfTargetMaxHp
				other.shieldUntil = now + ability.seconds
			end
		end
	elseif kind == AMBUSH_ID then
		-- Erster Schlag aus dem Hinterhalt: verstärkter Basisschlag, wenn das Ziel noch in Reichweite ist.
		local root = if target then host.playerRoot(target) else nil
		if target and root then
			local reach = monster.def.attackRange
				+ host.combat.basicAttack.rangeToleranceStuds
				+ host.combat.monster.bodyRadius
			if flat(root.Position - monster.root.Position).Magnitude <= reach then
				local factor: number = ability.firstHitDamageFactor
				host.hurtPlayer(
					monster,
					target,
					ForestRules.weaponDamage(host.derived, monster.def, monster.level) * factor,
					true
				)
			end
		end
	end
end

local function startCast(
	host: Host,
	monster: Monster,
	ability: ForestRules.Ability,
	ctx: Context,
	now: number
)
	local windup = ForestRules.windupOf(ability)
	local unbreakable = monster.elite or monster.boss
	monster.cast = AbilityRules.startCast(
		ability.id,
		windup,
		ForestRules.isInterruptible(ability),
		unbreakable,
		now
	)
	monster.castAbility = ability
	monster.castTarget = ctx.target
	monster.castPosition = groundPoint(host, ctx.targetRoot.Position)
	monster.castDirection = SkillGeometry.direction(monster.root.Position, ctx.targetRoot.Position)
	monster.humanoid:MoveTo(monster.root.Position)

	if ability.kind == "reposition" then
		monster.cast = nil
		monster.castAbility = nil
		local state = monster.abilityStates[ability.id]
		if state then
			AbilityRules.resolve(state, ForestRules.cooldownOf(ability), now)
		end
		runReposition(host, monster, ability, ctx)
		return
	end
	MonsterView.announceCast(monster, windup, host.combat.monster.thinkIntervalSeconds)
	if windup > 0 then
		showTelegraph(host, monster, ability, windup)
	else
		resolveCast(host, monster, now)
	end
end

-- Ein Schritt der Fähigkeiten für einen Gegner mit Ziel. Rückgabe: true, wenn er beschäftigt ist
-- (Vorwarnung, Zauber, Ansturm): dann weder Basisschlag noch Bewegung.
function MonsterAbilities.step(host: Host, monster: Monster, ctx: Context, now: number): boolean
	local cast = monster.cast
	if cast ~= nil then
		if AbilityRules.isDue(cast, now) then
			resolveCast(host, monster, now)
		else
			monster.humanoid:MoveTo(monster.root.Position)
			return true
		end
		return MonsterAbilities.isBusy(monster, now)
	end
	if now < monster.busyUntil then
		return true
	end

	local ids: { string } = {}
	local byId: { [string]: ForestRules.Ability } = {}
	for _, ability in monster.def.abilities do
		if ForestRules.isCastable(ability.kind) then
			table.insert(ids, ability.id)
			byId[ability.id] = ability
		end
	end
	local picked = AbilityRules.pick(ids, monster.abilityStates, now, function(id: string): boolean
		return eligible(host, monster, byId[id], ctx)
	end)
	if picked then
		startCast(host, monster, byId[picked], ctx, now)
		return MonsterAbilities.isBusy(monster, now)
	end
	return false
end

local function fireProjectile(
	host: Host,
	monster: Monster,
	ability: ForestRules.Ability,
	ctx: Context
)
	local ai = host.encounters.ai
	local origin = monster.root.Position + Vector3.new(0, ai.projectileHeightStuds, 0)
	local direction = (ctx.targetRoot.Position - origin).Unit
	local damage = abilityDamage(host, monster, ability.damageFactor)
	local orb = Instance.new("Part")
	orb.Name = "LightOrb"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.one * ai.projectileSizeStuds
	orb.Material = Enum.Material.Neon
	orb.Color = Color3.fromRGB(255, 240, 150)
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.Position = origin
	orb.Parent = Workspace
	task.spawn(function()
		local step: number = ai.projectileStepSeconds
		local lifetime = monster.def.attackRange / ability.projectileSpeed
			+ ai.projectileLifetimeExtraSeconds
		local elapsed = 0
		local position = origin
		while elapsed < lifetime do
			local nextPosition = position + direction * ability.projectileSpeed * step
			if not host.lineOfSight(position, nextPosition) then
				break
			end
			position = nextPosition
			orb.Position = position
			local hit = host.playersWithin(position, ai.projectileHitRadiusStuds)
			if #hit > 0 then
				host.hurtPlayer(monster, hit[1], damage, true)
				break
			end
			task.wait(step)
			elapsed += step
		end
		orb:Destroy()
	end)
end

-- Basisschlag auf das Ziel (im Abstand der KI). Der erste Schlag eines Hinterhalts hat Vorwarnung.
-- Rückgabe: true, wenn ein Schlag oder die Vorwarnung begonnen hat.
function MonsterAbilities.basicStrike(
	host: Host,
	monster: Monster,
	ctx: Context,
	now: number
): boolean
	if monster.ambushArmed then
		local ambush = ForestRules.abilityOfKind(monster.def, AMBUSH_ID)
		if ambush then
			monster.ambushArmed = false
			local windup = ambush.telegraphSeconds or 0
			local pseudo: ForestRules.Ability = {
				id = AMBUSH_ID,
				kind = AMBUSH_ID,
				telegraphSeconds = windup,
				firstHitDamageFactor = ambush.firstHitDamageFactor,
			}
			monster.cast = AbilityRules.startCast(AMBUSH_ID, windup, false, true, now)
			monster.castAbility = pseudo
			monster.castTarget = ctx.target
			monster.castPosition = monster.root.Position
			monster.humanoid:MoveTo(monster.root.Position)
			showTelegraph(host, monster, pseudo, windup)
			MonsterView.announceCast(monster, windup, host.combat.monster.thinkIntervalSeconds)
			return true
		end
	end
	if
		monster.def.attackKind ~= "melee"
		and not host.lineOfSight(monster.root.Position, ctx.targetRoot.Position)
	then
		return false
	end
	MonsterView.strike(monster, now, host.combat.monster.thinkIntervalSeconds)
	local projectile = ForestRules.abilityOfKind(monster.def, "projectile")
	if projectile then
		fireProjectile(host, monster, projectile, ctx)
		return true
	end
	host.hurtPlayer(
		monster,
		ctx.target,
		ForestRules.weaponDamage(host.derived, monster.def, monster.level),
		false
	)
	return true
end

-- Wohin der Gegner sich bewegen soll (statt direkt zum Ziel): Abstand halten (keepDistance) oder im Rudel
-- umringen (surround). nil = Standardweg zum Ziel.
function MonsterAbilities.desiredPoint(host: Host, monster: Monster, ctx: Context): Vector3?
	local origin = monster.root.Position
	local targetPosition = ctx.targetRoot.Position
	local ai = host.encounters.ai

	local keep = ForestRules.abilityOfKind(monster.def, "keepDistance")
	if keep and ctx.distance < keep.distanceStuds then
		local away = SkillGeometry.direction(targetPosition, origin)
		if away then
			local point = origin
				+ away * (keep.distanceStuds - ctx.distance + ai.keepDistanceExtraStuds)
			if
				flat(point - monster.home).Magnitude
				<= monster.def.leashDistance * ai.leashSafetyFactor
			then
				return point
			end
		end
		return origin
	end

	local surround = ForestRules.abilityOfKind(monster.def, "surround")
	if
		surround
		and monster.groupId ~= nil
		and ctx.distance <= monster.def.attackRange * ai.surroundApproachFactor
	then
		local members: { Monster } = {}
		for _, other in host.monsters() do
			if other.alive and other.groupId == monster.groupId then
				table.insert(members, other)
			end
		end
		table.sort(members, function(a: Monster, b: Monster): boolean
			return a.id < b.id
		end)
		local index = table.find(members, monster) or 1
		local angle = ForestRules.surroundAngle(index, #members, surround.minSpacingDegrees, 0)
		local radians = math.rad(angle)
		local offset = Vector3.new(math.cos(radians), 0, math.sin(radians))
			* (monster.def.attackRange * ai.surroundRadiusFactor)
		return targetPosition + offset
	end
	return nil
end

return MonsterAbilities
