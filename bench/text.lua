local function work()
  local total = 0
  for i = 1, 1000000 do
    local s = "item " .. i .. " of " .. total
    total = total + #s + string.find(s, "of", 1, true)
  end
  return total
end
print(work())
