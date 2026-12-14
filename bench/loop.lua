local function run()
    local total = 0
    for i = 1, 100000000 do
        total = total + i % 7
    end
    return total
end
print(run())
