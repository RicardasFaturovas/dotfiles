local colors = require("appearance")
local settings = require("settings")
local sbar = require("sketchybar")

-- Equivalent to the --bar domain
sbar.bar({
	color = colors.colors.TRANSPARENT,
	height = settings.height,
	padding_right = 9,
	padding_left = 9,
	sticky = "on",
	topmost = "window",
	y_offset = 5,
})
