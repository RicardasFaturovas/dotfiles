local appearance = require("appearance")
local app_icons = require("helpers.app_icons")
local sbar = require("sketchybar")

local WORKSPACES = { "B", "C", "M", "P", "S", "T", "V" }

local workspaces = {}
local workspace_order = {}

local function iconLine(apps)
	local icon_line = ""
	local seen = {}
	for _, app in ipairs(apps) do
		if not seen[app] then
			seen[app] = true
			local icon = app_icons[app] or app_icons["Default"]
			icon_line = icon_line .. " " .. icon
		end
	end
	return icon_line
end

-- Splits a tab-separated omniwmctl `--format tsv` line into its columns.
local function tsvColumns(line)
	local columns = {}
	for column in (line .. "\t"):gmatch("(.-)\t") do
		table.insert(columns, column)
	end
	return columns
end

local function updateWorkspaces()
	sbar.exec("omniwmctl query workspaces --format tsv", function(ws_output)
		local focused = {}
		local window_counts = {}
		local first_row = true
		for line in ws_output:gmatch("[^\r\n]+") do
			if first_row then
				first_row = false
			else
				local columns = tsvColumns(line)
				local name, is_current, counts = columns[2], columns[5], columns[7]
				if name then
					focused[name] = is_current == "yes"
					window_counts[name] = tonumber(counts and counts:match("total=(%d+)")) or 0
				end
			end
		end

		sbar.exec("omniwmctl query windows --format tsv", function(windows_output)
			local apps_by_workspace = {}
			local first_win_row = true
			for line in windows_output:gmatch("[^\r\n]+") do
				if first_win_row then
					first_win_row = false
				else
					local columns = tsvColumns(line)
					local app, workspace = columns[3], columns[5]
					if workspace and app then
						apps_by_workspace[workspace] = apps_by_workspace[workspace] or {}
						table.insert(apps_by_workspace[workspace], app)
					end
				end
			end

			for _, name in ipairs(WORKSPACES) do
				local workspace = workspaces[name]
				if workspace then
					local is_active = focused[name] or false
					local has_windows = (window_counts[name] or 0) > 0
					local label_string = (apps_by_workspace[name] and iconLine(apps_by_workspace[name])) or " —"

					sbar.animate("tanh", 10, function()
						workspace:set({
							drawing = has_windows,
							icon = { highlight = is_active },
							label = { highlight = is_active, string = label_string },
						})
					end)
				end
			end
		end)
	end)
end

local style = appearance.styles.workspace

for _, name in ipairs(WORKSPACES) do
	local item_name = "workspace." .. name

	local workspace = sbar.add("item", item_name, {
		background = style.background,
		click_script = "omniwmctl workspace focus-name " .. name,
		drawing = false, -- Hide all items at first
		icon = {
			color = style.icon.color,
			highlight_color = style.icon.highlight_color,
			font = style.icon.font,
			padding_left = style.icon.padding_left,
			padding_right = style.icon.padding_right,
			drawing = true,
			string = name,
		},
		label = {
			color = style.label.color,
			highlight_color = style.label.highlight_color,
			font = style.label.font,
			padding_left = style.label.padding_left,
			padding_right = style.label.padding_right,
			y_offset = style.label.y_offset,
			drawing = true,
		},
	})

	workspaces[name] = workspace
	table.insert(workspace_order, item_name)
end

local bracket_items = { "apple" }
for _, item_name in ipairs(workspace_order) do
	table.insert(bracket_items, item_name)
end
sbar.add("bracket", "left", bracket_items, {
	background = { color = appearance.colors.BASE },
})

updateWorkspaces()

-- Root is used to handle event subscriptions.
local root = sbar.add("item", { drawing = false })

-- Fired by the omniwm-sketchybar-bridge LaunchAgent, which watches omniwm's
-- IPC (`omniwmctl watch active-workspace,windows-changed`) and re-triggers this
-- event whenever the focused workspace or window set changes.
root:subscribe("omniwm_workspace_change", updateWorkspaces)

-- Subscribe to front app changes too, so the icon line refreshes when windows move
root:subscribe("front_app_switched", updateWorkspaces)
