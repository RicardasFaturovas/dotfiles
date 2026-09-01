local icons = require("icons")
local colors = require("appearance").colors
local sbar = require("sketchybar")

local FIREFOX_BUNDLE_ID = "org.mozilla.firefox"
local NOWPLAYING_CLI = "/opt/homebrew/bin/nowplaying-cli"
local cache_dir = os.getenv("HOME") .. "/.cache/sketchybar"
local artwork_path = cache_dir .. "/now_playing_artwork.jpg"
local nowplaying_cache = cache_dir .. "/now_playing_raw.json"

os.execute("mkdir -p " .. cache_dir)

local media = sbar.add("item", "widgets.media", {
	position = "right",
	update_freq = 2,
	drawing = false,
	background = { drawing = false },
	icon = {
		string = icons.media.note,
		color = colors.blue_bright,
	},
	label = {
		color = colors.blue_bright,
		max_chars = 30,
	},
	popup = { align = "center", horizontal = true, height = 140 },
})

-- Popup layout is a single horizontal flow (sketchybar has no independent
-- rows/columns), so "rows" above the buttons are faked by giving each of
-- those items the SAME width as the 3-button row (150) and a negative
-- padding_left equal to that full width, which pulls them back to start at
-- the exact same x the button row started at instead of sitting beside it.
-- Pulling back by only half the width (rather than the full width) leaves
-- the flow's total measured width at ~0, which also collapses the popup's
-- own background box to nothing — pulling back the full width keeps the
-- flow's total width accounting at a real 150, so the background box (and
-- the popup's own centering within the bar) sizes correctly too.
local BUTTON_ROW_WIDTH = 150
local CENTER_PULL_BACK = -BUTTON_ROW_WIDTH

local popup_art = sbar.add("item", "widgets.media.popup_art", {
	position = "popup." .. media.name,
	width = BUTTON_ROW_WIDTH,
	padding_left = CENTER_PULL_BACK,
	y_offset = 40,
	icon = {
		string = icons.media.record,
		align = "center",
		width = BUTTON_ROW_WIDTH,
		color = colors.blue_bright,
		font = { size = 32 },
	},
	label = { drawing = false },
	background = {
		height = 64,
		corner_radius = 8,
		color = colors.transparent,
		-- background.image has no "align" property, and (unlike icon) it
		-- doesn't center itself within the item's width — it renders
		-- pinned to the left edge, so it needs a manual offset to center
		-- a 64pt image inside this 150pt-wide item: (150 - 64) / 2.
		image = { scale = 0.5, padding_left = (BUTTON_ROW_WIDTH - 64) / 2, drawing = false },
	},
})

local popup_title = sbar.add("item", "widgets.media.popup_title", {
	position = "popup." .. media.name,
	width = BUTTON_ROW_WIDTH,
	padding_left = CENTER_PULL_BACK,
	y_offset = -5,
	icon = { drawing = false },
	label = {
		string = "",
		align = "center",
		width = BUTTON_ROW_WIDTH,
		max_chars = 20,
		color = colors.blue_bright,
		font = { size = 10 },
	},
	background = { color = colors.SURFACE },
})

-- Declared after popup_art/popup_title (rather than in visual top-to-bottom
-- order) so these are last in the popup's item stack: sketchybar's popup hit
-- box for a flow item spans the full popup height regardless of y_offset, so
-- since these buttons overlap popup_art/popup_title's x-range, whichever is
-- added last wins hit-testing. Buttons need the click, so they go last.
sbar.add("item", {
	position = "popup." .. media.name,
	width = 50,
	y_offset = -50,
	icon = { string = icons.media.back, align = "center", width = 50 },
	label = { drawing = false },
	background = { color = colors.SURFACE },
	click_script = NOWPLAYING_CLI .. " previous",
})
sbar.add("item", {
	position = "popup." .. media.name,
	width = 50,
	y_offset = -50,
	icon = { string = icons.media.play_pause, align = "center", width = 50 },
	label = { drawing = false },
	background = { color = colors.SURFACE },
	click_script = NOWPLAYING_CLI .. " togglePlayPause",
})
sbar.add("item", {
	position = "popup." .. media.name,
	width = 50,
	y_offset = -50,
	icon = { string = icons.media.forward, align = "center", width = 50 },
	label = { drawing = false },
	background = { color = colors.SURFACE },
	click_script = NOWPLAYING_CLI .. " next",
})

-- `sbar.exec`'s callback relays results to Lua over a Mach message sent from
-- the forked child that ran the command; that send silently never arrives
-- whenever the child talks to mediaremoted over XPC first (i.e. any
-- nowplaying-cli invocation), and separately, output containing a bare
-- `{`/`}` gets misparsed by SbarLua as a structured table instead of a
-- string. So nowplaying-cli always runs synchronously via os.execute (a
-- plain blocking system() call, sidestepping both issues), and results are
-- read back asynchronously via plain shell commands (grep/sed/wc) whose
-- sbar.exec callback relays fine.

-- `nowplaying-cli get artworkData` is broken (returns "null" even when
-- artwork exists), so artwork is pulled out of the get-raw JSON cache
-- instead, unescaping JSON's `\/` before base64-decoding it. Not every
-- track exposes artwork over MediaRemote (e.g. many YouTube videos don't),
-- so popup_art falls back to the record icon when no artwork is found.
local function update_artwork()
	os.execute(
		[[grep -o '"kMRMediaRemoteNowPlayingInfoArtworkData" : "[^"]*"' ]]
			.. nowplaying_cache
			.. [[ | sed -E 's/^"[^"]+" : "//; s/"$//; s/\\\//\//g' | base64 -d > ]]
			.. artwork_path
			.. " 2>/dev/null"
	)
	-- Raw artwork comes back at whatever resolution the source app embedded
	-- (often 300px+), and sketchybar draws background images at their native
	-- size rather than fitting them to the item's background.height, so it
	-- has to be resized down to the popup_art box before sketchybar sees it.
	os.execute("sips -z 128 128 " .. artwork_path .. " >/dev/null 2>&1")
	sbar.exec("wc -c < " .. artwork_path, function(size)
		local has_artwork = (tonumber(size) or 0) > 0
		popup_art:set({
			icon = { drawing = not has_artwork },
			background = { image = { string = artwork_path, drawing = has_artwork } },
		})
	end)
end

-- `nowplaying-cli get bundleIdentifier` is broken on 2.1.0 (always null even
-- when get-raw's kMRMediaRemoteNowPlayingInfoClientBundleIdentifier is set),
-- so bundle id, title, artist and playback rate are all pulled from get-raw.
-- `nowplaying-cli get-raw` itself takes ~2-3s to return (mediaremoted XPC
-- round-trip), which is longer than update_freq, so running it in the
-- foreground would block sketchybar's main thread almost continuously.
-- Backgrounding it (`&`) lets os.execute return immediately; the read below
-- picks up whatever the previous poll wrote (or a fresh write that lands
-- moments later), trading a poll cycle of staleness for a responsive UI.
local function read_media_cache()
	sbar.exec("grep -E 'NowPlayingInfo(Title|Artist|ClientBundleIdentifier|BundleIdentifier)' " .. nowplaying_cache, function(result)
		local title = result:match('"kMRMediaRemoteNowPlayingInfoTitle"%s*:%s*"(.-)"')
		local artist = result:match('"kMRMediaRemoteNowPlayingInfoArtist"%s*:%s*"(.-)"')
		local bundle_id = result:match('"kMRMediaRemoteNowPlayingInfoClientBundleIdentifier"%s*:%s*"(.-)"')
			or result:match('"kMRMediaRemoteNowPlayingInfoBundleIdentifier"%s*:%s*"(.-)"')

		local is_firefox = bundle_id == FIREFOX_BUNDLE_ID

		if not (is_firefox and title and artist) then
			media:set({ drawing = false })
			return
		end

		media:set({ drawing = true, label = artist .. " - " .. title })
		popup_title:set({ label = artist .. " - " .. title })
		update_artwork()
	end)
end

local function poll_media()
	os.execute(NOWPLAYING_CLI .. " get-raw > " .. nowplaying_cache .. " 2>/dev/null &")
	sbar.delay(1, read_media_cache)
end

media:subscribe({ "routine", "system_woke" }, poll_media)

media:subscribe("mouse.clicked", function()
	media:set({ popup = { drawing = "toggle" } })
end)

media:subscribe("mouse.exited.global", function()
	media:set({ popup = { drawing = false } })
end)
