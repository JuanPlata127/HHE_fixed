
local GearConfigurations = {}

GearConfigurations.Gears = {
	["Gravity Coil 1"] = {
		Order = 1,
		Price = 500,
		ProductId = 3581742196,
		Description = "Reduces gravity by 75%!",
		Image = "rbxassetid://114304528744198",
	},
	["Speed Coil 1"] = {
		Order = 2,
		Price = 2500,
		ProductId = 3581742282,
		Description = "Run super fast!",
		Image = "rbxassetid://100028659920965",
	},
	["Slap Glove 2"] = {
		Order = 3,
		Price = 6000,
		ProductId = 3581742416,
		Description = "Slap further!",
		Image = "rbxassetid://110065799025897",
	},
	["Speed Coil 2"] = {
		Order = 4,
		Price = 15000,
		ProductId = 3581742509,
		Description = "Run even fast!",
		Image = "rbxassetid://86727825063758",
	},
	["Slap Glove 3"] = {
		Order = 5,
		Price = 35000,
		ProductId = 3581742585,
		Description = "Slap even further!",
		Image = "rbxassetid://82414172515002",
	},
	["Speed Coil 3"] = {
		Order = 6,
		Price = 100000,
		ProductId = 3581742666,
		Description = "Run extra fast!",
		Image = "rbxassetid://101659709850297",
	},
	["Rainbow Carpet"] = {
		Order = 7,
		Price = 250000,
		ProductId = 3581742741,
		Description = "Fly around on a magic carpet.",
		Image = "rbxassetid://103960524961268",
	},
}

function GearConfigurations.GetGear(name: string)
	local data = GearConfigurations.Gears[name]
	if data then
		local copy = table.clone(data)
		copy.Name = name
		return copy
	end
	return nil
end

function GearConfigurations.GetSortedList()
	local list = {}
	for name, data in pairs(GearConfigurations.Gears) do
		local entry = table.clone(data)
		entry.Name = name
		table.insert(list, entry)
	end
	table.sort(list, function(a, b) return a.Order < b.Order end)
	return list
end

function GearConfigurations.GetGearByProductId(id: number)
	for name, data in pairs(GearConfigurations.Gears) do
		if data.ProductId == id then
			return name
		end
	end
	return nil
end

return GearConfigurations
