---@toc_entry Commands
---@tag phantom-commands
---@text
--- # Commands ~
---
--- phantom.nvim provides the following user commands:
---
--- `:PhantomToggle` - Toggle bookmark annotation visibility
--- `:PhantomAnnotate [text]` - Add or edit annotation for bookmark at cursor
--- `:PhantomDelete` - Delete bookmark at current line
--- `:PhantomNext` - Jump to next bookmark
--- `:PhantomPrev` - Jump to previous bookmark
--- `:PhantomList` - Open interactive picker to browse all bookmarks
--- `:PhantomClear` - Clear all bookmarks in current buffer
--- `:PhantomClearAll` - Clear all bookmarks across all files
--- `:PhantomChangeDataDir [path]` - Change bookmark data directory (for project-specific bookmarks)
--- `:PhantomSetGroup [group]` - Set group for bookmark at cursor (omit to clear)
--- `:PhantomAddTag <tag>` - Add tag to bookmark at cursor
--- `:PhantomRemoveTag <tag>` - Remove tag from bookmark at cursor
--- `:PhantomClearGroup [group]` - Clear all bookmarks in a group
--- `:PhantomNextInGroup [group]` - Jump to next bookmark in group
--- `:PhantomPrevInGroup [group]` - Jump to previous bookmark in group
--- `:PhantomPickerGroup [group]` - Open picker filtered to a group
--- `:PhantomPickerTag <tag>` - Open picker filtered to a tag
---

-- phantom.nvim plugin loader
-- This file is automatically sourced by Neovim when the plugin is installed

-- Prevent loading twice
if vim.g.loaded_phantom == 1 then
	return
end
vim.g.loaded_phantom = 1

---@class PhantomCommandInfo
---@field fn string
---@field desc string
---@field has_args? boolean
---@field args? table

---@type table<string, PhantomCommandInfo>
local commands = {
	PhantomToggle = { fn = "toggle_annotation", desc = "Toggle bookmark annotation visibility" },
	PhantomAnnotate = { fn = "annotate", desc = "Add/edit annotation", has_args = true },
	PhantomClear = { fn = "clear", desc = "Clear bookmarks in current file" },
	PhantomClearAll = { fn = "clear_all", desc = "Clear all bookmarks" },
	PhantomNext = { fn = "next", desc = "Jump to next bookmark" },
	PhantomPrev = { fn = "prev", desc = "Jump to previous bookmark" },
	PhantomDelete = { fn = "delete", desc = "Delete bookmark at current line" },
	PhantomQf = { fn = "to_quickfix", desc = "Send Buffer Annotations to Quickfix List", args = { current_buffer = true } },
	PhantomQfAll = { fn = "to_quickfix", desc = "Send All Annotations to Quickfix List" },
	PhantomChangeDataDir = { fn = "change_data_dir", desc = "Change bookmark data directory", has_args = true },
	PhantomSetGroup = { fn = "set_group", desc = "Set group for bookmark at cursor", has_args = true },
	PhantomAddTag = { fn = "add_tag", desc = "Add tag to bookmark at cursor", has_args = true },
	PhantomRemoveTag = { fn = "remove_tag", desc = "Remove tag from bookmark at cursor", has_args = true },
	PhantomClearGroup = { fn = "clear_group", desc = "Clear all bookmarks in group", has_args = true },
	PhantomNextInGroup = { fn = "next_in_group", desc = "Jump to next bookmark in group", has_args = true },
	PhantomPrevInGroup = { fn = "prev_in_group", desc = "Jump to previous bookmark in group", has_args = true },
}

for name, info in pairs(commands) do
	vim.api.nvim_create_user_command(name, function(opts)
		if info.has_args and opts.args ~= "" then
			require("phantom.api")[info.fn](opts.args)
		elseif info.args then
			require("phantom.api")[info.fn](info.args)
		else
			require("phantom.api")[info.fn]()
		end
	end, { desc = info.desc, nargs = info.has_args and "?" or 0 })
end

-- Special case for PhantomList (uses picker)
vim.api.nvim_create_user_command("PhantomList", function()
	require("phantom.picker").show()
end, { desc = "List all bookmarks" })

-- Picker filtered by group
vim.api.nvim_create_user_command("PhantomPickerGroup", function(opts)
	local group = opts.args ~= "" and opts.args or nil
	require("phantom.picker").show_group(group)
end, { desc = "List bookmarks in group", nargs = "?" })

-- Picker filtered by tag
vim.api.nvim_create_user_command("PhantomPickerTag", function(opts)
	if opts.args == "" then
		vim.notify("phantom.nvim: Tag required", vim.log.levels.WARN)
		return
	end
	require("phantom.picker").show_tag(opts.args)
end, { desc = "List bookmarks with tag", nargs = 1 })

-- lazy-loaded after startup: UIEnter already fired, set up immediately
-- normal startup: defer to avoid dashboard plugin conflicts
if vim.v.vim_did_enter == 1 then
	vim.schedule(function()
		local phantom = require("phantom")
		phantom._setup_restoration_autocmd()
		phantom.setup_autocmds()
	end)
else
	vim.api.nvim_create_autocmd("UIEnter", {
		once = true,
		callback = function()
			vim.schedule(function()
				local phantom = require("phantom")
				phantom._setup_restoration_autocmd()
				phantom.setup_autocmds()
			end)
		end,
	})
end
