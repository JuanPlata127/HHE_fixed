
local NumberFormatter = {}

local SUFFIXES = {"k", "M", "B", "T", "qd", "Qn", "sx", "Sp", "O", "N", "de"}

function NumberFormatter.Format(n: number): string
	if not n then return "0" end
	n = math.floor(n)

	if n < 1000 then
		return tostring(n)
	end

	local i = math.floor(math.log(n, 1000))

	local v = math.pow(10, (i * 3))
	local num = n / v

	local text = string.format("%.1f", num)

	text = text:gsub("%.0$", "")

	return text .. (SUFFIXES[i] or "??")
end

return NumberFormatter