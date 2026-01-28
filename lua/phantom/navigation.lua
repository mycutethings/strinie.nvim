---@class NavigationModule
---@field next fun(): boolean
---@field prev fun(): boolean
---@field next_in_group fun(group: string|nil): boolean
---@field prev_in_group fun(group: string|nil): boolean

---@type NavigationModule
---@diagnostic disable-next-line: missing-fields
local M = {}

local utils = require("phantom.utils")

---@private
---@type StoreModule|nil
local store = nil

---@private
---@type HooksModule|nil
local hooks = nil

---@private
local function ensure_modules()
	if not store then
		store = require("phantom.store")
	end
	if not hooks then
		hooks = require("phantom.hooks")
	end
end

---@private
---@param direction "next"|"prev"
---@return boolean
local function navigate_bookmark(direction)
	ensure_modules()
	---@cast store -nil
	---@cast hooks -nil

	local bufnr = vim.api.nvim_get_current_buf()
	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))

	if filepath == "" then
		vim.notify("phantom.nvim: Cannot navigate bookmarks in unnamed buffer", vim.log.levels.WARN)
		return false
	end

	local cursor = vim.api.nvim_win_get_cursor(0)
	local current_line = cursor[1]
	local current_col = cursor[2]
	local file_bookmarks = store.get_sorted_bookmarks_for_file(filepath)

	if #file_bookmarks == 0 then
		vim.notify("phantom.nvim: No bookmarks in current buffer", vim.log.levels.INFO)
		return false
	end

	---@param bookmark Bookmark The bookmark to jump to
	local function jump_to(bookmark)
		vim.cmd("normal! m'")
		vim.api.nvim_win_set_cursor(0, { bookmark.line, current_col })
		hooks.emit("navigation", {
			bookmark = bookmark,
			bufnr = bufnr,
			direction = direction,
			from_line = current_line,
			to_line = bookmark.line,
		})
	end

	if #file_bookmarks == 1 then
		vim.notify("phantom.nvim: Only one bookmark in current buffer", vim.log.levels.INFO)
		jump_to(file_bookmarks[1])
		return true
	end

	local is_next = direction == "next"

	if is_next then
		for _, bookmark in ipairs(file_bookmarks) do
			if bookmark.line > current_line then
				jump_to(bookmark)
				return true
			end
		end
		jump_to(file_bookmarks[1])
	else
		for i = #file_bookmarks, 1, -1 do
			if file_bookmarks[i].line < current_line then
				jump_to(file_bookmarks[i])
				return true
			end
		end
		jump_to(file_bookmarks[#file_bookmarks])
	end

	return true
end

---@return boolean
function M.next()
	return navigate_bookmark("next")
end

---@return boolean
function M.prev()
	return navigate_bookmark("prev")
end

---@private
---@param direction "next"|"prev"
---@param group string|nil
---@return boolean
local function navigate_in_group(direction, group)
	ensure_modules()
	---@cast store -nil
	---@cast hooks -nil

	local bufnr = vim.api.nvim_get_current_buf()
	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))
	local cursor = vim.api.nvim_win_get_cursor(0)
	local current_line = cursor[1]
	local current_col = cursor[2]

	local group_bookmarks = store.get_bookmarks_by_group(group)
	if #group_bookmarks == 0 then
		local name = group or "default"
		vim.notify("phantom.nvim: No bookmarks in group '" .. name .. "'", vim.log.levels.INFO)
		return false
	end

	-- sorted by file then line for deterministic navigation order
	table.sort(group_bookmarks, function(a, b)
		if a.file == b.file then
			return a.line < b.line
		end
		return a.file < b.file
	end)

	local current_idx = nil
	for i, bm in ipairs(group_bookmarks) do
		local bm_file = utils.normalize_filepath(bm.file)
		if bm_file == filepath and bm.line == current_line then
			current_idx = i
			break
		end
	end

	---@param bookmark Bookmark
	local function jump_to(bookmark)
		local bookmark_file = utils.normalize_filepath(bookmark.file)
		if bookmark_file ~= filepath then
			local target_bufnr = vim.fn.bufnr(bookmark_file)
			if target_bufnr ~= -1 and vim.api.nvim_buf_is_loaded(target_bufnr) then
				vim.api.nvim_set_current_buf(target_bufnr)
			else
				vim.cmd("edit " .. vim.fn.fnameescape(bookmark.file))
			end
			bufnr = vim.api.nvim_get_current_buf()
			filepath = bookmark_file
		end
		pcall(vim.cmd, "normal! m'")
		vim.api.nvim_win_set_cursor(0, { bookmark.line, 0 })
		hooks.emit("navigation", {
			bookmark = bookmark,
			bufnr = bufnr,
			direction = direction,
			from_line = current_line,
			to_line = bookmark.line,
			group = group,
		})
	end

	if #group_bookmarks == 1 then
		local name = group or "default"
		vim.notify("phantom.nvim: Only one bookmark in group '" .. name .. "'", vim.log.levels.INFO)
		jump_to(group_bookmarks[1])
		return true
	end

	local is_next = direction == "next"

	if current_idx then
		-- on a group bookmark, navigate relative to it
		if is_next then
			local next_idx = current_idx + 1
			if next_idx > #group_bookmarks then
				next_idx = 1
			end
			jump_to(group_bookmarks[next_idx])
		else
			local prev_idx = current_idx - 1
			if prev_idx < 1 then
				prev_idx = #group_bookmarks
			end
			jump_to(group_bookmarks[prev_idx])
		end
	else
		-- not on a group bookmark, find nearest in direction
		if is_next then
			for _, bm in ipairs(group_bookmarks) do
				local bm_file = utils.normalize_filepath(bm.file)
				if bm_file == filepath and bm.line > current_line then
					jump_to(bm)
					return true
				end
			end
			jump_to(group_bookmarks[1])
		else
			for i = #group_bookmarks, 1, -1 do
				local bm = group_bookmarks[i]
				local bm_file = utils.normalize_filepath(bm.file)
				if bm_file == filepath and bm.line < current_line then
					jump_to(bm)
					return true
				end
			end
			jump_to(group_bookmarks[#group_bookmarks])
		end
	end

	return true
end

-- navigates across files, wraps around, nil for default group
---@param group string|nil
---@return boolean
function M.next_in_group(group)
	return navigate_in_group("next", group)
end

-- navigates across files, wraps around, nil for default group
---@param group string|nil
---@return boolean
function M.prev_in_group(group)
	return navigate_in_group("prev", group)
end

return M
