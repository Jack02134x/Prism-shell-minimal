-- Minimalistic Prism starter
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.bind("SUPER + Return", hl.dsp.exec_cmd("kitty"))
hl.bind("SUPER + E", hl.dsp.exec_cmd("thunar"))
hl.bind("SUPER + C", hl.dsp.window.close())
hl.bind("SUPER + SHIFT + M", hl.dsp.exit())

for index = 1, 10 do
    local key = tostring(index % 10)
    hl.bind("SUPER + " .. key, hl.dsp.focus({ workspace = index }))
    hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ workspace = index }))
end
