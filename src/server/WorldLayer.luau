--!strict
-- WorldLayer: Nummer der Ebene, die dieser Server gebaut hat (T-0027). Quelle: data/world/layers.json
-- (buildLayer; 0 = Entwicklungs-Level) und data/balance/encounters.json (devLayer für Entwicklungs-Level).
-- Gegnerstufe, Starterbonus und Todesregeln hängen an dieser Nummer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WorldLayer = {}

local cached: number? = nil

function WorldLayer.current(): number
	if cached == nil then
		local layers: any = require(
			ReplicatedStorage:WaitForChild("Data"):WaitForChild("world"):WaitForChild("layers") :: ModuleScript
		)
		local encounters: any = require(
			ReplicatedStorage:WaitForChild("Data")
				:WaitForChild("balance")
				:WaitForChild("encounters") :: ModuleScript
		)
		local build = layers.buildLayer
		if type(build) == "number" and build >= 1 then
			cached = build
		else
			cached = encounters.devLayer
		end
	end
	return cached :: number
end

-- true: ein Entwicklungs-Level (buildLayer 0, z. B. testwelt) ohne Ebenenregeln; dort bleiben die Test-Puppen.
function WorldLayer.isDevelopment(): boolean
	local layers: any = require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("world"):WaitForChild("layers") :: ModuleScript
	)
	return not (type(layers.buildLayer) == "number" and layers.buildLayer >= 1)
end

return WorldLayer
