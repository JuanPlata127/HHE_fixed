local SUFFIXES = { "", "K", "M", "B", "T" }

local function FormatNumber(n: number): string
	if n < 1000 then
		return tostring(math.floor(n))
	end

	local index = math.floor(math.log10(n) / 3)
	index = math.min(index, #SUFFIXES - 1)

	local divisor = 10 ^ (index * 3)
	local shortened = n / divisor

	if shortened >= 100 then
		return string.format("%d%s", shortened, SUFFIXES[index + 1])
	elseif shortened >= 10 then
		return string.format("%.1f%s", shortened, SUFFIXES[index + 1])
	else
		return string.format("%.2f%s", shortened, SUFFIXES[index + 1])
	end
end

return FormatNumber
