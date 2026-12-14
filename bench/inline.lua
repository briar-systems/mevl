local function lerp(a, b, t) return a + (b - a) * t end
local function clamp01(x) return x < 0 and 0 or (x > 1 and 1 or x) end
local function work()
  local total = 0
  for i = 1, 20000000 do
    total = total + lerp(0, 10, clamp01(i / 20000000))
  end
  return total
end
print(work())
