---@toc_entry Sidekick
---@tag phantom-sidekick
---@text
--- # Sidekick ~
---
--- Integration with sidekick.nvim (https://github.com/folke/sidekick.nvim).
--- Provides bookmark locations in a format compatible with sidekick's location system.
---

---@class SidekickModule
---@field get_locations fun(opts?: SidekickOpts): string

---@private
---@type SidekickModule
---@diagnostic disable-next-line: missing-fields
local M = {}

---@class SidekickOpts
---@field current_buffer? boolean If true, return only bookmarks for the current buffer (default: false)
---@field append_annotations? boolean If true, append annotation text to each location (default: true)

---@private
---@param absolute_path string
---@return string
local function to_relative_path(absolute_path)
	local relative = vim.fn.fnamemodify(absolute_path, ":.")
	-- If the path couldn't be made relative (e.g., different drive on Windows),
	-- return the original path
	if relative == "" then
		return absolute_path
	end
	return relative
end

-- returns `- @/{path} :L{line} - "{note}"` format
---@param opts? SidekickOpts
---@return string
function M.get_locations(opts)
	opts = opts or {}

	local append_annotations = opts.append_annotations
	if append_annotations == nil then
		append_annotations = true
	end
	local current_buffer = opts.current_buffer or false

	local api = require("phantom.api")
	local bookmarks = api.get_bookmarks()

	if #bookmarks == 0 then
		return ""
	end

	if current_buffer then
		local current_file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":p")
		local filtered = {}
		for _, bookmark in ipairs(bookmarks) do
			if bookmark.file == current_file then
				table.insert(filtered, bookmark)
			end
		end
		bookmarks = filtered
	end

	if #bookmarks == 0 then
		return ""
	end

	table.sort(bookmarks, function(a, b)
		if a.file == b.file then
			return a.line < b.line
		end
		return a.file < b.file
	end)

	local lines = {}
	for _, bookmark in ipairs(bookmarks) do
		local relative_path = to_relative_path(bookmark.file)
		local line_str = string.format("- @/%s :L%d", relative_path, bookmark.line)

		if append_annotations and bookmark.note and bookmark.note ~= "" then
			line_str = line_str .. string.format(' - "%s"', bookmark.note)
		end

		table.insert(lines, line_str)
	end

	return table.concat(lines, "\n")
end

return M
