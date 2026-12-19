--!strict
-- Telegraph: sichtbare Vorwarnung am Boden (T-0027, combat.md „Vorwarnung“). Der Server legt einen roten Kreis
-- oder eine rote Linie an, deren Füllung in `seconds` wächst; danach verschwindet sie. Die Teile sind
-- Anzeige (nicht kollidierbar, nicht abfragbar); der Treffer wird vom Server nach Ablauf geprüft.
-- Art und Audio hängen über den CombatService-Hook „Telegraph“ an. Alle Maße aus data/balance/encounters.json.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local FOLDER_NAME = "Telegraphs"
local TAG = "Telegraph"

local settings: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("encounters") :: ModuleScript
).telegraph

local Telegraph = {}

local folder: Folder? = nil

local function getFolder(): Folder
	if folder == nil or folder.Parent == nil then
		local created = Instance.new("Folder")
		created.Name = FOLDER_NAME
		created.Parent = Workspace
		folder = created
	end
	return folder :: Folder
end

local function color(key: string): Color3
	local value = settings[key]
	return Color3.fromRGB(value[1], value[2], value[3])
end

local function basePart(name: string, tint: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = tint
	part.Transparency = transparency
	return part
end

-- Kreis (Radius in Studs) um center, Füllung wächst in seconds. Rückgabe: Funktion zum vorzeitigen Entfernen.
function Telegraph.circle(center: Vector3, radius: number, seconds: number): () -> ()
	local thickness: number = settings.thicknessStuds
	local groundOffset: number = settings.groundOffsetStuds
	local origin = CFrame.new(center + Vector3.new(0, groundOffset, 0))
		* CFrame.Angles(0, 0, math.pi / 2)

	local outer = basePart("TelegraphCircle", color("outerColor"), settings.outerTransparency)
	outer.Shape = Enum.PartType.Cylinder
	outer.Size = Vector3.new(thickness, radius * 2, radius * 2)
	outer.CFrame = origin
	CollectionService:AddTag(outer, TAG)
	outer:SetAttribute("Seconds", seconds)

	local inner = basePart("Fill", color("fillColor"), settings.fillTransparency)
	inner.Shape = Enum.PartType.Cylinder
	local startSize = math.max(0.2, radius * 2 * settings.fillStartFraction)
	inner.Size = Vector3.new(thickness * 1.2, startSize, startSize)
	inner.CFrame = origin
	inner.Parent = outer
	outer.Parent = getFolder()

	TweenService:Create(
		inner,
		TweenInfo.new(math.max(seconds, 0.05), Enum.EasingStyle.Linear),
		{ Size = Vector3.new(thickness * 1.2, radius * 2, radius * 2) }
	):Play()
	task.delay(seconds + settings.lingerSeconds, function()
		outer:Destroy()
	end)
	return function()
		outer:Destroy()
	end
end

-- Linie ab origin in waagerechte Richtung direction (Einheitsvektor), Länge und Breite in Studs.
function Telegraph.line(
	origin: Vector3,
	direction: Vector3,
	length: number,
	width: number,
	seconds: number
): () -> ()
	local thickness: number = settings.thicknessStuds
	local groundOffset: number = settings.groundOffsetStuds
	local middle = origin + direction * (length / 2) + Vector3.new(0, groundOffset, 0)
	local frame = CFrame.lookAt(middle, middle + direction)

	local outer = basePart("TelegraphLine", color("outerColor"), settings.outerTransparency)
	outer.Size = Vector3.new(width, thickness, length)
	outer.CFrame = frame
	CollectionService:AddTag(outer, TAG)
	outer:SetAttribute("Seconds", seconds)

	local inner = basePart("Fill", color("fillColor"), settings.fillTransparency)
	local startLength = math.max(0.2, length * settings.fillStartFraction)
	inner.Size = Vector3.new(width, thickness * 1.2, startLength)
	-- Füllung wächst vom Anfang der Linie nach vorn.
	inner.CFrame = frame * CFrame.new(0, 0, (length - startLength) / 2)
	inner.Parent = outer
	outer.Parent = getFolder()

	TweenService:Create(inner, TweenInfo.new(math.max(seconds, 0.05), Enum.EasingStyle.Linear), {
		Size = Vector3.new(width, thickness * 1.2, length),
		CFrame = frame,
	}):Play()
	task.delay(seconds + settings.lingerSeconds, function()
		outer:Destroy()
	end)
	return function()
		outer:Destroy()
	end
end

-- Bleibende Zone (Sporenwolke): Kreis, der seconds sichtbar bleibt (ohne wachsende Füllung).
function Telegraph.zone(center: Vector3, radius: number, seconds: number): () -> ()
	local thickness: number = settings.thicknessStuds
	local zone = basePart("TelegraphZone", color("zoneColor"), settings.zoneTransparency)
	zone.Shape = Enum.PartType.Cylinder
	zone.Size = Vector3.new(thickness, radius * 2, radius * 2)
	zone.CFrame = CFrame.new(center + Vector3.new(0, settings.groundOffsetStuds, 0))
		* CFrame.Angles(0, 0, math.pi / 2)
	CollectionService:AddTag(zone, TAG)
	zone:SetAttribute("Seconds", seconds)
	zone.Parent = getFolder()
	task.delay(seconds, function()
		zone:Destroy()
	end)
	return function()
		zone:Destroy()
	end
end

return Telegraph
