--!strict
-- StatWindowView: Fenster zum Verteilen freier Statpunkte (T-0056), gebaut aus ListWindow. Zeigt Attribute
-- mit Plus/Minus, geplante Verteilung, Rest der freien Punkte und die Vorschau der Werte (StatPlan). Gesendet
-- wird erst nach "Bestätigen" mit zweitem Druck (Punkte sind derzeit endgültig). Nur Darstellung; ob eine
-- Verteilung gilt, entscheidet der Server. Wireframe: design/ui/stats.md. Texte: data/localization/stats.json.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterPreview = require(ReplicatedStorage.Shared.CharacterPreview)
local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local EquipmentStats = require(ReplicatedStorage.Shared.EquipmentStats)
local StatPlan = require(ReplicatedStorage.Shared.StatPlan)
local ListWindow = require(script.Parent.ListWindow)
local UiText = require(script.Parent.UiText)

local WINDOW_NAME = "StatWindow"
local DISPLAY_ORDER = 17 -- wie die anderen Listenfenster zwischen HUD (6) und Skillbaum (20)
local STEP_BUTTON_WIDTH = 64
local PLANNED_NOTE_WIDTH = 64
local PREVIEW_NOTE_WIDTH = 220
local CONFIRM_SECONDS = 3
local MINUS = 1 -- Knopf-Nummern der Attributzeile
local PLUS = 2
local PERCENT_IDS = { critChance = true, merchantDiscount = true }
local DECIMAL_IDS = { manaRegen = true, damage = true }

export type View = {
	toggle: () -> (),
	hide: () -> (),
	isShown: () -> boolean,
	setData: (character: StatPlan.CharacterInfo?, classes: StatPlan.ClassInfo?) -> (),
}

local StatWindowView = {}

local function format(id: string, value: number): string
	if PERCENT_IDS[id] then
		return CharacterPreview.formatPercent(value)
	end
	return CharacterPreview.formatNumber(value, if DECIMAL_IDS[id] then 1 else 0)
end

-- submit: sendet die Punkte je Attribut (Reihenfolge stats.json) und liefert (ok, code) des Servers.
function StatWindowView.new(
	rules: CharacterRules.Rules,
	combat: CombatRules.Config?,
	submit: (args: { number }) -> (boolean, string),
	gearFor: (classId: string) -> EquipmentStats.Gear?
): View
	local character: StatPlan.CharacterInfo? = nil
	local classes: StatPlan.ClassInfo? = nil
	local plan: StatPlan.Plan = {}
	local armedAt: number? = nil
	local sending = false
	local answer: { text: string, isError: boolean }? = nil
	local cap = rules.stats.attributeCap
	local order = rules.stats.attributes

	local window = ListWindow.new({
		name = WINDOW_NAME,
		displayOrder = DISPLAY_ORDER,
		backAction = "StatWindowBack",
		onHidden = function()
			-- Ein neuer Besuch beginnt ohne halbe Planung.
			plan = {}
			armedAt = nil
			answer = nil
		end,
	})
	window.setTitle(UiText.get("ui.stats.title"))
	window.setCloseText(UiText.get("ui.stats.close"))

	local attributeRows: { [string]: ListWindow.Row } = {}
	local derivedRows: { [string]: ListWindow.Row } = {}
	local built = false
	local render: () -> ()

	local function change(id: string, delta: number)
		local current = character
		if current == nil or sending then
			return
		end
		plan = StatPlan.change(plan, id, delta, current, cap)
		armedAt = nil
		answer = nil
		render()
	end

	local function send()
		local current = character
		if current == nil or sending or StatPlan.total(plan) == 0 then
			return
		end
		sending = true
		render()
		local ok, code = submit(StatPlan.request(plan, order))
		sending = false
		if ok then
			plan = {}
		end
		answer = { text = UiText.get("stats.answer." .. code), isError = not ok }
		render()
	end

	local function onConfirm()
		local now = os.clock()
		if armedAt and now - armedAt <= CONFIRM_SECONDS then
			armedAt = nil
			send()
			return
		end
		armedAt = now
		answer = nil
		render()
		task.delay(CONFIRM_SECONDS, function()
			if armedAt == now then
				armedAt = nil
				render()
			end
		end)
	end

	local confirmAction = window.addAction(UiText.get("ui.stats.confirm"), onConfirm)
	local resetAction = window.addAction(UiText.get("ui.stats.reset"), function()
		plan = {}
		armedAt = nil
		answer = nil
		render()
	end)

	local function build(preview: StatPlan.Preview)
		window.clear()
		window.addSection(UiText.get("ui.stats.section.attributes"))
		for _, row in preview.attributes do
			local id = row.id
			attributeRows[id] = window.addRow({
				title = "",
				note = "",
				noteWidth = PLANNED_NOTE_WIDTH,
				buttons = {
					{
						text = UiText.get("ui.stats.minus"),
						width = STEP_BUTTON_WIDTH,
						onActivated = function()
							change(id, -1)
						end,
					},
					{
						text = UiText.get("ui.stats.plus"),
						width = STEP_BUTTON_WIDTH,
						onActivated = function()
							change(id, 1)
						end,
					},
				},
			})
		end
		window.addSection(UiText.get("ui.stats.section.preview"))
		for _, row in preview.derived do
			derivedRows[row.id] = window.addRow({
				title = UiText.get("derived." .. row.id),
				note = "",
				noteWidth = PREVIEW_NOTE_WIDTH,
				buttons = {},
			})
		end
		built = true
	end

	render = function()
		local current = character
		if current == nil then
			window.setInfo(UiText.get("ui.stats.loading"))
			confirmAction.setEnabled(false)
			resetAction.setEnabled(false)
			return
		end
		local profile = StatPlan.classProfile(rules, current.startClass, classes)
		local preview =
			StatPlan.preview(rules, combat, current, classes, plan, gearFor(profile.classId))
		if not built then
			build(preview)
		end
		local planned = StatPlan.total(plan)
		window.setInfo(UiText.get("ui.stats.info", {
			level = current.level,
			points = current.freePoints - planned,
		}))

		local className = UiText.get("class." .. preview.classId .. ".name")
		for _, row in preview.attributes do
			local widgets = attributeRows[row.id]
			local value = if row.planned > 0
				then UiText.get("ui.stats.change", { before = row.current, after = row.after })
				else tostring(row.current)
			local title = UiText.get("attr." .. row.id) .. ": " .. value
			local detail = UiText.get("attr." .. row.id .. ".explain")
			if row.recommended then
				title ..= "   " .. UiText.get("ui.stats.recommended")
				detail = UiText.get("ui.stats.recommendedFor", { class = className })
					.. " "
					.. detail
			end
			widgets.setTitle(title)
			widgets.setDetail(detail)
			widgets.setNote(if row.planned > 0 then "+" .. row.planned else "")
			widgets.setButtonEnabled(MINUS, not sending and row.planned > 0)
			widgets.setButtonEnabled(
				PLUS,
				not sending and StatPlan.canAdd(plan, row.id, current, cap)
			)
		end

		local changes: { string } = {}
		for _, row in preview.derived do
			local before, after = format(row.id, row.before), format(row.id, row.after)
			local widgets = derivedRows[row.id]
			if before == after then
				widgets.setNote(before)
			else
				widgets.setNote(UiText.get("ui.stats.change", { before = before, after = after }))
				table.insert(
					changes,
					UiText.get("ui.stats.summaryItem", {
						name = UiText.get("derived." .. row.id),
						before = before,
						after = after,
					})
				)
			end
		end
		window.setSummary(
			if #changes > 0
				then table.concat(changes, " · ")
				else UiText.get("ui.stats.summaryHint")
		)

		if sending then
			window.setMessage(UiText.get("ui.stats.sending"), false)
		elseif answer then
			window.setMessage(answer.text, answer.isError)
		elseif current.freePoints == 0 then
			window.setMessage(UiText.get("ui.stats.noPoints"), false)
		else
			window.setMessage(UiText.get("ui.stats.finalNote"), false)
		end
		confirmAction.setText(
			UiText.get(if armedAt then "ui.stats.confirmAgain" else "ui.stats.confirm")
		)
		confirmAction.setEnabled(not sending and planned > 0)
		resetAction.setEnabled(not sending and planned > 0)
	end

	local view = {} :: View

	function view.setData(newCharacter: StatPlan.CharacterInfo?, newClasses: StatPlan.ClassInfo?)
		local before = character
		character = newCharacter
		classes = newClasses
		if newCharacter then
			plan = StatPlan.reconcile(plan, newCharacter, cap, order)
			if before and before.freePoints ~= newCharacter.freePoints then
				armedAt = nil
			end
		end
		render()
	end

	function view.toggle()
		render()
		window.toggle()
	end

	function view.hide()
		window.hide()
	end

	function view.isShown(): boolean
		return window.isShown()
	end

	return view
end

return StatWindowView
