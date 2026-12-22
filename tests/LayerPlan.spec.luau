--!strict
-- Tests für ReplicatedStorage.Shared.LayerPlan (Ebenenliste, T-0024).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local LayerPlan = require(ReplicatedStorage.Shared.LayerPlan)

local tests: { [string]: () -> () } = {}

local LAYERS_PER_THEME = 10
local RULES: LayerPlan.Rules = {
	maxLayer = 100,
	layersPerTheme = LAYERS_PER_THEME,
	villageLayers = { [3] = true, [8] = true, [13] = true },
}

local function raw(layers: { any }): any
	return { version = 1, devLevel = "testwelt", buildLayer = 0, layers = layers }
end

local function rawWith(key: string, value: any): any
	local result = raw({})
	result[key] = value
	return result
end

tests["Typ nach Ebenennummer: Hauptstadt, Boss, Wegstein, Dorf, normal"] = function()
	local expected: { [number]: string } = {
		[1] = "capital",
		[11] = "capital",
		[91] = "capital",
		[10] = "boss",
		[100] = "boss",
		[5] = "waystone",
		[15] = "waystone",
		[95] = "waystone",
		[3] = "village",
		[8] = "village",
		[13] = "village",
		[2] = "normal",
		[4] = "normal",
		[9] = "normal",
		[12] = "normal",
	}
	for layer, kind in expected do
		Expect.equal(
			LayerPlan.expectedKind(layer, LAYERS_PER_THEME, RULES.villageLayers),
			kind,
			"Ebene " .. layer
		)
	end
	-- Wegstein-Ebene geht einem Dorf vor.
	Expect.equal(LayerPlan.expectedKind(5, LAYERS_PER_THEME, { [5] = true }), "waystone", "x5")
end

tests["gültige Liste wird gelesen und nach Ebene sortiert"] = function()
	local plan, err = LayerPlan.load(
		raw({
			{ layer = 3, kind = "village", level = "moosbruck" },
			{ layer = 1, kind = "capital", level = "lindenrast" },
			{ layer = 2, kind = "normal", level = "ebene-2" },
		}),
		RULES
	)
	Expect.isNil(err, "Fehler")
	assert(plan, "Plan fehlt")
	Expect.equal(#plan.entries, 3, "Einträge")
	Expect.equal(plan.entries[1].layer, 1, "sortiert: erste")
	Expect.equal(plan.entries[3].layer, 3, "sortiert: letzte")
	Expect.equal(plan.byLayer[3].level, "moosbruck", "Nachschlagen")
	Expect.equal(plan.devLevel, "testwelt", "devLevel")
	Expect.equal(plan.buildLayer, 0, "buildLayer")
end

tests["ohne buildLayer wird das Entwicklungs-Level gebaut, mit buildLayer die Ebene"] = function()
	local devPlan = LayerPlan.load(raw({}), RULES)
	assert(devPlan, "Plan fehlt")
	local name, entry = LayerPlan.selectBuild(devPlan)
	Expect.equal(name, "testwelt", "Name")
	Expect.isNil(entry, "kein Eintrag")

	local data = raw({ { layer = 1, kind = "capital", level = "lindenrast" } })
	data.buildLayer = 1
	local layerPlan, err = LayerPlan.load(data, RULES)
	Expect.isNil(err, "Fehler")
	assert(layerPlan, "Plan fehlt")
	local layerName, layerEntry = LayerPlan.selectBuild(layerPlan)
	Expect.equal(layerName, "lindenrast", "Name der Ebene")
	assert(layerEntry, "Eintrag fehlt")
	Expect.equal(layerEntry.kind, "capital", "Typ")
end

tests["ungültige Köpfe werden abgelehnt"] = function()
	local cases: { { data: any, expected: string } } = {
		{ data = "kaputt", expected = "keine Tabelle" },
		{ data = rawWith("version", 2), expected = "version" },
		{ data = rawWith("devLevel", "a/b"), expected = "devLevel" },
		{ data = rawWith("devLevel", 5), expected = "devLevel" },
		{ data = rawWith("buildLayer", -1), expected = "buildLayer" },
		{ data = rawWith("buildLayer", 101), expected = "buildLayer" },
		{ data = rawWith("buildLayer", 1.5), expected = "buildLayer" },
		{ data = rawWith("layers", nil), expected = "layers" },
	}
	for index, case in cases do
		local plan, err = LayerPlan.load(case.data, RULES)
		Expect.isNil(plan, "Fall " .. index)
		Expect.contains(err, case.expected, "Meldung Fall " .. index)
	end
end

tests["ungültige Einträge werden mit Ebene benannt"] = function()
	local cases: { { layers: { any }, expected: string } } = {
		{ layers = { { layer = 0, kind = "normal", level = "a" } }, expected = "layer" },
		{ layers = { { layer = 101, kind = "normal", level = "a" } }, expected = "layer" },
		{ layers = { { layer = 2.5, kind = "normal", level = "a" } }, expected = "layer" },
		{ layers = { { layer = 2, kind = "normal", level = "" } }, expected = "Ebene 2: level" },
		{ layers = { { layer = 2, kind = "normal", level = "a b" } }, expected = "Ebene 2: level" },
		{ layers = { { layer = 2, kind = "dungeon", level = "a" } }, expected = "unbekannter Typ" },
		{ layers = { "text" }, expected = "keine Tabelle" },
		{
			layers = {
				{ layer = 2, kind = "normal", level = "a" },
				{ layer = 2, kind = "normal", level = "b" },
			},
			expected = "Ebene 2 steht mehrfach",
		},
		{
			layers = {
				{ layer = 2, kind = "normal", level = "a" },
				{ layer = 4, kind = "normal", level = "a" },
			},
			expected = 'Level "a" wird von Ebene 2 und Ebene 4',
		},
	}
	for index, case in cases do
		local plan, err = LayerPlan.load(raw(case.layers), RULES)
		Expect.isNil(plan, "Fall " .. index)
		Expect.contains(err, case.expected, "Meldung Fall " .. index)
	end
end

tests["Typ muss zum Weltplan passen"] = function()
	local cases: { { layer: number, kind: string, expected: string } } = {
		{ layer = 1, kind = "normal", expected = 'Weltplan verlangt "capital"' },
		{ layer = 10, kind = "normal", expected = 'Weltplan verlangt "boss"' },
		{ layer = 5, kind = "village", expected = 'Weltplan verlangt "waystone"' },
		{ layer = 3, kind = "normal", expected = 'Weltplan verlangt "village"' },
		{ layer = 4, kind = "village", expected = 'Weltplan verlangt "normal"' },
	}
	for _, case in cases do
		local plan, err =
			LayerPlan.load(raw({ { layer = case.layer, kind = case.kind, level = "x" } }), RULES)
		Expect.isNil(plan, "Ebene " .. case.layer)
		Expect.contains(err, case.expected, "Meldung Ebene " .. case.layer)
	end
end

local function themeEntries(first: number, last: number): { any }
	local entries: { any } = {}
	for layer = last, first, -1 do
		table.insert(entries, {
			layer = layer,
			kind = LayerPlan.expectedKind(layer, LAYERS_PER_THEME, RULES.villageLayers),
			level = "ebene" .. layer,
		})
	end
	return entries
end

tests["buildTheme fehlt = 0, außerhalb der Themen abgelehnt"] = function()
	local plan = LayerPlan.load(raw({}), RULES)
	assert(plan, "Plan fehlt")
	Expect.equal(plan.buildTheme, 0, "Standard")
	for _, value in { -1, 11, 1.5, "1" } do
		local bad, err = LayerPlan.load(rawWith("buildTheme", value), RULES)
		Expect.isNil(bad, "abgelehnt: " .. tostring(value))
		Expect.contains(err, "buildTheme", "Meldung")
	end
end

tests["selectWorld: Thema vor Ebene vor Entwicklungs-Level, der Place vor der Datei"] = function()
	local data = raw(themeEntries(1, 20))
	local function select(
		buildTheme: number,
		buildLayer: number,
		placeTheme: number
	): LayerPlan.Selection
		data.buildTheme = buildTheme
		data.buildLayer = buildLayer
		local plan = LayerPlan.load(data, RULES)
		assert(plan, "Plan fehlt")
		local selection = LayerPlan.selectWorld(plan, placeTheme, LAYERS_PER_THEME)
		assert(selection, "Auswahl fehlt")
		return selection
	end
	local dev = select(0, 0, 0)
	Expect.equal(dev.mode, "dev", "Testwelt")
	Expect.equal(#dev.entries, 0, "keine Ebenen")
	local single = select(0, 4, 0)
	Expect.equal(single.mode, "layer", "Einzelebene")
	Expect.equal(single.entries[1].layer, 4, "Ebene 4")
	local theme = select(2, 4, 0)
	Expect.equal(theme.mode, "theme", "Thema")
	Expect.equal(theme.theme, 2, "Thema 2")
	Expect.equal(#theme.entries, 10, "zehn Ebenen")
	Expect.equal(theme.entries[1].layer, 11, "beginnt mit der Hauptstadt")
	Expect.equal(theme.entries[10].layer, 20, "endet mit dem Boss")
	Expect.equal(select(2, 4, 1).theme, 1, "Place gewinnt")
end

tests["selectWorld: fehlende Ebenen eines Themas werden genannt"] = function()
	local plan = LayerPlan.load(raw(themeEntries(1, 8)), RULES)
	assert(plan, "Plan fehlt")
	local selection, err = LayerPlan.selectWorld(plan, 1, LAYERS_PER_THEME)
	Expect.isNil(selection, "keine Auswahl")
	Expect.contains(err, "9, 10", "Ebenen")
end

tests["buildLayer ohne Eintrag wird abgelehnt"] = function()
	local data = raw({ { layer = 1, kind = "capital", level = "lindenrast" } })
	data.buildLayer = 2
	local plan, err = LayerPlan.load(data, RULES)
	Expect.isNil(plan, "Plan")
	Expect.contains(err, "buildLayer 2", "Meldung")
end

tests["Ebenen mit Dorf kommen aus settlements.json"] = function()
	local villages, err = LayerPlan.villageLayers({
		{ level = 1, type = "capital" },
		{ level = 3, type = "village" },
		{ level = 8, type = "village" },
	})
	Expect.isNil(err, "Fehler")
	assert(villages, "Ergebnis fehlt")
	Expect.equal(villages[3], true, "Ebene 3")
	Expect.equal(villages[8], true, "Ebene 8")
	Expect.isNil(villages[1], "Hauptstadt ist kein Dorf")

	local bad, badErr = LayerPlan.villageLayers({ { type = "village" } })
	Expect.isNil(bad, "ohne level")
	Expect.contains(badErr, "level", "Meldung")
	local notTable, notTableErr = LayerPlan.villageLayers(5)
	Expect.isNil(notTable, "keine Liste")
	Expect.truthy(notTableErr, "Meldung keine Liste")
end

tests["data/world/layers.json ist gültig und passt zu settlements.json und places.json"] = function()
	local worldData = ReplicatedStorage.Data.world
	local settlements: any = require(worldData.settlements :: ModuleScript)
	local villages, villageErr = LayerPlan.villageLayers(settlements)
	Expect.isNil(villageErr, "settlements.json")
	assert(villages, "Dörfer fehlen")
	Expect.equal(next(villages) ~= nil, true, "Dörfer gefunden")

	local layersRaw: any = require(worldData.layers :: ModuleScript)
	local plan, err = LayerPlan.load(layersRaw, {
		maxLayer = 100,
		layersPerTheme = LAYERS_PER_THEME,
		villageLayers = villages,
	})
	Expect.isNil(err, "layers.json")
	assert(plan, "Plan fehlt")
	-- Jede Hauptstadt und jedes Dorf aus settlements.json hat nach dem Weltplan den passenden Typ.
	for _, settlement in settlements do
		local expected = LayerPlan.expectedKind(settlement.level, LAYERS_PER_THEME, villages)
		Expect.equal(expected, settlement.type, "Siedlung auf Ebene " .. settlement.level)
	end
end

return tests
