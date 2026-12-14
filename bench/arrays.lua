local function work()
  local total = 0
  for round = 1, 20 do
    local xs = {}
    for i = 1, 500000 do
      xs[#xs + 1] = i
    end
    for i = 1, #xs do
      total = total + xs[i]
    end
    for _, x in ipairs(xs) do
      total = total - x * 0.5
    end
  end
  return total
end
print(work())
