local appearance = require("appearance")
local sbar = require("sketchybar")

sbar.add("bracket", "right", {
	"widgets.battery",
	"widgets.volume.bracket",
	"calendar",
}, {
	background = {
		color = appearance.colors.BASE,
	},
})
