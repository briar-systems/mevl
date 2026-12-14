local function work()
  local total = 0
  local bag = {a = 0}
  local names = {"a", "b", "c", "d", "e", "f", "g", "h"}
  for i = 1, 3000000 do
    local key = names[i % 8 + 1]
    bag[key] = i
    total = total + bag[key] + bag.a
  end
  return total
end
print(work())
