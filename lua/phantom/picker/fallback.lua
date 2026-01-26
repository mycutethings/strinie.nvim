---@toc_entry Picker Fallback
---@tag phantom-picker-fallback
---@text
--- # Picker Fallback ~
---
--- Fallback picker implementation using vim.ui.select.
--- Used when neither Snacks.nvim nor Telescope.nvim is available.
---
--- This picker provides basic functionality:
---   - `<CR>`: Jump to the selected bookmark
---
--- Note: Delete and edit annotation actions are not available in the fallback picker.

---@type PickerModule
---@diagnostic disable-next-line: missing-fields
local M = {}

local utils = require("phantom.picker.utils")

--- Check if the fallback picker is available
--- Always returns true since vim.ui.select is built into Neovim
---@return boolean available Always true
function M.is_available()
	return true
end

--- Set the parent picker module reference
--- No-op for fallback since it doesn't support delete/edit actions that need reopening
---@param _ PickerRouter The parent picker module (unused)
function M.set_picker_module(_)
	-- No-op: fallback doesn't support actions that need reopening
end

--- Show the fallback picker using vim.ui.select
---@param _opts? table Options (unused, for interface compliance)
---@param filter? PickerFilter Optional filter for group/tag
---@return boolean success Always returns true
function M.show(_opts, filter)
	local api = utils.get_api()

	local bookmarks = api.get_bookmarks()
	if filter then
		bookmarks = utils.filter_bookmarks(bookmarks, filter)
	end
	if #bookmarks == 0 then
		local msg = "phantom.nvim: No bookmarks found"
		if filter and filter.group then
			msg = msg .. " in group '" .. filter.group .. "'"
		elseif filter and filter.tag then
			msg = msg .. " with tag '" .. filter.tag .. "'"
		end
		vim.notify(msg, vim.log.levels.INFO)
		return true
	end

	-- Build prompt based on filter
	local prompt = "Phantomings"
	if filter and filter.group then
		prompt = prompt .. " [" .. filter.group .. "]"
	elseif filter and filter.tag then
		prompt = prompt .. " #" .. filter.tag
	end

	vim.ui.select(utils.build_picker_items(bookmarks), {
		prompt = prompt,
		format_item = function(item)
			return item.text
		end,
	}, function(choice)
		if not choice then
			return
		end
		utils.jump_to_bookmark(choice)
	end)

	return true
end

return M
