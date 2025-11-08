local colors = require("colors")
local icons = require("icons")
local settings = require("settings")
local app_icons = require("helpers.app_icons")

local LIST_ALL = "aerospace list-workspaces --all"
local LIST_CURRENT = "aerospace list-workspaces --focused"
local LIST_WINDOWS = "aerospace list-windows --all --format '%{workspace}'"
local spaces = {}

-- Function to get workspaces that have applications
local function getWorkspacesWithApps(callback)
	sbar.exec(LIST_WINDOWS, function(windowsOutput)
		local workspacesWithApps = {}
		for workspaceName in windowsOutput:gmatch("[^\r\n]+") do
			if workspaceName and workspaceName ~= "" then
				workspacesWithApps[workspaceName] = true
			end
		end
		-- Always include the currently focused workspace
		sbar.exec(LIST_CURRENT, function(focusedWorkspaceOutput)
			local focusedWorkspaceName = focusedWorkspaceOutput:match("[^\r\n]+")
			if focusedWorkspaceName then
				workspacesWithApps[focusedWorkspaceName] = true
			end
			callback(workspacesWithApps)
		end)
	end)
end


local function addWorkspaceItem(workspaceName)
	local space = "workspace_" .. workspaceName

	-- Add workspace item
	spaces[space] = sbar.add("item", space, {
		label = {
			string = workspaceName,
			padding_right = 10,
			color = colors.muted,
			highlight_color = colors.pine,
		},
		padding_right = 2,
		padding_left = 2,
		background = {
			color = colors.base,
			border_width = 1,
			height = 24,
			border_color = colors.subtle,
			corner_radius = 9,
		},
		click_script = "aerospace workspace " .. workspaceName,
	})

	-- Aerospace-Event
	spaces[space]:subscribe("aerospace_workspace_change", function(env)
		-- Check if the current workspace is focused
		sbar.exec(LIST_CURRENT, function(focusedWorkspaceOutput)
			local focusedWorkspaceName = focusedWorkspaceOutput:match("[^\r\n]+")
			for sid, spaceItem in pairs(spaces) do
				if spaceItem ~= nil then
					local isSelected = sid == "workspace_" .. focusedWorkspaceName
					-- Update item highlight and background
					spaceItem:set({
						label = { highlight = isSelected },
						background = { border_color = isSelected and colors.subtle or colors.subtle }
					})
					-- Update bracket background only for the current workspace
					if space == sid then
						space_bracket:set({
							background = { border_color = isSelected and colors.muted or colors.transparent }
						})
					end
				else
					print("Error: Item '" .. sid .. "' not found.")
				end
			end
		end)
	end)
end




-- Function to add specific Workspaces
local specificWorkspaces = {"B", "C", "P", "S", "T", "V"}

for _, workspaceName in ipairs(specificWorkspaces) do
	addWorkspaceItem(workspaceName)
end

-- First Iteration
sbar.exec(LIST_CURRENT, function(focusedWorkspaceOutput)
	local focusedWorkspaceName = focusedWorkspaceOutput:match("[^\r\n]+")
	for sid, space in pairs(spaces) do
		local isSelected = sid == "workspace_" .. focusedWorkspaceName
		space:set({
			label = { highlight = isSelected },
			background = { border_color = isSelected and colors.subtle or colors.overlay }
		})
	end
end)
