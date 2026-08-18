local appearance = require("appearance")
local sbar = require("sketchybar")

sbar.add("bracket", "right", {
	"widgets.volume2",
	"widgets.volume1",
	"widgets.media",
	"widgets.battery",
	"calendar",
}, {
	background = {
		color = appearance.colors.BASE,
		border_width = 2,
		border_color = appearance.colors.SUBTLE,
	},
})
