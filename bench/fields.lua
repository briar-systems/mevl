local vec = {}
vec.__index = vec
function vec.step(self, dx, dy)
  self.x = self.x + dx
  self.y = self.y + dy
end
local function work()
  local v = setmetatable({x = 0, y = 0}, vec)
  for i = 1, 20000000 do
    v:step(1, 2)
    v.x = v.x - v.y * 0.25
  end
  return v.x + v.y
end
print(work())
