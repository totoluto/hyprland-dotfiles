local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local file = io.open(config .. "/yozora/autostart.tsv", "r")
if not file then return end

-- Match every mapped window, not just the launcher's first process or splash.
for line in file:lines() do
    local workspace, classes = line:match("^(%d+)\t([%w_., -]+)\t")
    if workspace and tonumber(workspace) >= 1 and tonumber(workspace) <= 10 then
        local pattern = classes:gsub("%.", "\\."):gsub(",", "|")
        hl.window_rule({
            match = { class = "(?i)^(" .. pattern .. ")$" },
            workspace = workspace .. " silent",
        })
    end
end
file:close()
