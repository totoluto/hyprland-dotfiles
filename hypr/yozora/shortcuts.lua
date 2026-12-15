-- Values are data, never user-supplied Lua. Keep dispatchers in their original config.
local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local file = io.open(config .. "/yozora/shortcuts.tsv", "r")
local overrides = {}
if file then
    for line in file:lines() do
        local name, chord = line:match("^([^\t]+)\t([%w_ +]+)$")
        if name then overrides[name] = chord end
    end
    file:close()
end

return function(name, default, dispatcher)
    return hl.bind(overrides[name] or default, dispatcher, { description = "Yozora|" .. name .. "|" .. default })
end
