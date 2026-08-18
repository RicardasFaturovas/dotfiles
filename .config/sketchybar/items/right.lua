local appearance = require("appearance")
local sbar = require("sketchybar")

sbar.add("bracket", "right", {
	"widgets.battery",
	"widgets.media",
	"widgets.volume.bracket",
	"calendar",
}, {
	background = {
		color = appearance.colors.BASE,
	},
})
