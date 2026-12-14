local floor, abs = math.floor, math.abs
local function work()
  local total = 0
  for i = 1, 10000000 do
    total = total + floor(i / 3) + abs(i - 5000000)
  end
  return total
end
print(work())
