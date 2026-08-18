local appearance = require("appearance")
local app_icons = require("helpers.app_icons")
local sbar = require("sketchybar")

local WORKSPACES = { "B", "C", "W", "P", "S", "T", "V" }

-- Root is used to handle event subscriptions
local root = sbar.add("item", { drawing = false })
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

local function updateWorkspaces()
	sbar.exec("aerospace list-workspaces --monitor all --empty no", function(non_empty_output)
		local non_empty = {}
		for name in non_empty_output:gmatch("[^\r\n]+") do
			non_empty[name] = true
		end

		sbar.exec("aerospace list-workspaces --focused", function(focused_output)
			local focused = focused_output:match("[^\r\n]+")

			sbar.exec("aerospace list-windows --all --format '%{workspace}|%{app-name}'", function(windows_output)
				local apps_by_workspace = {}
				for line in windows_output:gmatch("[^\r\n]+") do
					local workspace, app = line:match("^(.-)|(.*)$")
					if workspace and app then
						apps_by_workspace[workspace] = apps_by_workspace[workspace] or {}
						table.insert(apps_by_workspace[workspace], app)
					end
				end

				for _, name in ipairs(WORKSPACES) do
					local workspace = workspaces[name]
					if workspace then
						local is_active = name == focused
						local has_windows = non_empty[name] or is_active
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
	end)
end

local style = appearance.styles.workspace

for _, name in ipairs(WORKSPACES) do
	local item_name = "workspace." .. name

	local workspace = sbar.add("item", item_name, {
		background = style.background,
		click_script = "aerospace workspace " .. name,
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

updateWorkspaces()

-- AeroSpace triggers this custom event (see aerospace.toml exec-on-workspace-change)
-- whenever the focused workspace changes.
root:subscribe("aerospace_workspace_change", updateWorkspaces)

-- Subscribe to front app changes too, so the icon line refreshes when windows move
root:subscribe("front_app_switched", updateWorkspaces)

local bracket_items = { "apple" }
for _, item_name in ipairs(workspace_order) do
	table.insert(bracket_items, item_name)
end

sbar.add("bracket", "left", bracket_items, {
	background = {
		color = appearance.colors.BASE,
		border_width = 2,
		border_color = appearance.colors.SUBTLE,
	},
})
