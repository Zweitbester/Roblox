--!strict
-- MonsterBarRules: wann die Lebensleiste eines Gegners zu sehen ist (T-0062). Rein; Werte:
-- data/balance/combat.json -> healthBar. Abstand = Figur des Spielers zum Gegner (nicht Kamera).
-- Tests: tests/MonsterBarRules.spec.luau.

export type Config = {
	radiusStuds: number, -- normale Sichtweite
	engagedRadiusStuds: number, -- für kürzlich selbst getroffene Gegner
	engagedSeconds: number,
	bossRadiusStuds: number, -- Arena
	maxCameraStuds: number, -- BillboardGui.MaxDistance (Kameraabstand, reine Obergrenze)
}

local MonsterBarRules = {}

function MonsterBarRules.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "combat.json: healthBar fehlt"
	end
	for _, key in
		{
			"radiusStuds",
			"engagedRadiusStuds",
			"engagedSeconds",
			"bossRadiusStuds",
			"maxCameraStuds",
		}
	do
		local value = raw[key]
		if type(value) ~= "number" or not (value > 0 and value < math.huge) then
			return nil, string.format("combat.json: healthBar.%s muss größer 0 sein", key)
		end
	end
	if raw.engagedRadiusStuds < raw.radiusStuds or raw.maxCameraStuds < raw.bossRadiusStuds then
		return nil, "combat.json: healthBar: Radien widersprechen sich"
	end
	return raw :: any, nil
end

function MonsterBarRules.visible(
	config: Config,
	distance: number,
	boss: boolean,
	hidden: boolean,
	engagedUntil: number?,
	now: number
): boolean
	if hidden then
		return false
	end
	if boss then
		return distance <= config.bossRadiusStuds
	end
	if engagedUntil ~= nil and now < engagedUntil then
		return distance <= config.engagedRadiusStuds
	end
	return distance <= config.radiusStuds
end

return MonsterBarRules
