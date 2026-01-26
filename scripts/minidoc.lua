-- run with: :lua MiniDoc.generate() or :luafile scripts/minidoc.lua

local MiniDoc = require("mini.doc")
_G.MiniDoc = MiniDoc

-- define order for the docs
local files = {
	"lua/phantom/init.lua", -- Main module, introduction, TOC
	"lua/phantom/config.lua", -- Configuration options
	"lua/phantom/api.lua", -- Public API functions
	"lua/phantom/persistence.lua", -- Bookmark structure
	"lua/phantom/picker.lua", -- Picker integration
	"lua/phantom/sidekick.lua", -- Sidekick integration
	"plugin/phantom.lua", -- Commands
}

MiniDoc.generate(files, "doc/phantom.txt")
