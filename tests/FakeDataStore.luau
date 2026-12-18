--!strict
-- FakeDataStore: DataStore im Speicher für Studio-Tests (gleiche Schnittstelle wie UniqueItems.Store).
-- UpdateAsync verhält sich wie das Original: Ändert sich der Wert, während der Callback läuft,
-- läuft der Callback mit dem neuen Wert erneut; gibt er nil zurück, wird nichts geschrieben.
-- Steuerung für Tests:
--   failNext    – so viele der nächsten Aufrufe werfen einen Fehler (simulierter Ausfall)
--   interleave  – Funktion, die beim nächsten UpdateAsync einmal zwischen Callback und Schreiben läuft
--                 (simuliert einen zweiten Server, der gleichzeitig schreibt)

export type FakeDataStore = {
	data: { [string]: any },
	versions: { [string]: number },
	failNext: number,
	interleave: ((key: string) -> ())?,
	transformCalls: number,
	UpdateAsync: (
		self: FakeDataStore,
		key: string,
		transform: (current: any, keyInfo: any) -> ...any
	) -> any,
	GetAsync: (self: FakeDataStore, key: string) -> any,
	write: (self: FakeDataStore, key: string, value: any) -> (),
}

local FakeDataStore = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

local function maybeFail(self: FakeDataStore)
	if self.failNext > 0 then
		self.failNext -= 1
		error("FakeDataStore: simulierter Fehler", 0)
	end
end

function FakeDataStore.new(): FakeDataStore
	local fake = {
		data = {},
		versions = {},
		failNext = 0,
		interleave = nil,
		transformCalls = 0,
	} :: FakeDataStore

	function fake.UpdateAsync(
		self: FakeDataStore,
		key: string,
		transform: (any, any) -> ...any
	): any
		maybeFail(self)
		while true do
			local version = self.versions[key] or 0
			self.transformCalls += 1
			local value = transform(deepCopy(self.data[key]), nil)
			local hook = self.interleave
			if hook then
				self.interleave = nil
				hook(key)
			end
			if (self.versions[key] or 0) == version then
				if value == nil then
					return nil
				end
				self:write(key, value)
				return deepCopy(value)
			end
			-- Ein anderer Schreiber war schneller: Callback mit dem neuen Wert erneut aufrufen.
		end
	end

	function fake.GetAsync(self: FakeDataStore, key: string): any
		maybeFail(self)
		return deepCopy(self.data[key])
	end

	-- Schreibt direkt (für Testaufbau und simulierte zweite Server).
	function fake.write(self: FakeDataStore, key: string, value: any): ()
		self.data[key] = deepCopy(value)
		self.versions[key] = (self.versions[key] or 0) + 1
	end

	return fake
end

return FakeDataStore
