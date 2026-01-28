---@class RestorationModule
---@field restore_buffer_bookmarks fun(bufnr: number, annotations_visible: boolean): boolean
---@field cleanup_buffer_tracking fun(bufnr: number)
---@field reset_tracking fun()

---@type RestorationModule
---@diagnostic disable-next-line: missing-fields
local M = {}

local utils = require("phantom.utils")

---@private
---@type table<number, boolean>
local restored_buffers = {}

---@private
---@type StoreModule|nil
local store = nil
---@private
---@type DisplayModule|nil
local display = nil

---@private
local function ensure_modules()
	if not store then
		store = require("phantom.store")
	end
	if not display then
		display = require("phantom.display")
	end
end

---@param bufnr number
---@param bookmark Bookmark
---@param annotations_visible boolean
local function restore_bookmark_display(bufnr, bookmark, annotations_visible)
	ensure_modules()
	---@cast display -nil

	if not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end

	-- cleanup old extmarks to prevent orphans
	if bookmark.extmark_id then
		display.delete_bookmark_mark(bufnr, bookmark.extmark_id)
		display.unplace_sign(bufnr, bookmark.extmark_id)
	end

	-- Clean up old annotation extmark if it exists
	if bookmark.annotation_extmark_id then
		display.hide_annotation(bufnr, bookmark.annotation_extmark_id)
	end

	local extmark_id = display.set_bookmark_mark(bufnr, bookmark)
	if not extmark_id then
		return
	end

	bookmark.extmark_id = extmark_id
	display.place_sign(bufnr, bookmark.line, extmark_id)

	if bookmark.note and annotations_visible then
		local annotation_extmark_id = display.show_annotation(bufnr, bookmark.line, bookmark.note)
		bookmark.annotation_extmark_id = annotation_extmark_id
	end
end

-- called automatically when buffers are opened
---@param bufnr number
---@param annotations_visible boolean
---@return boolean
function M.restore_buffer_bookmarks(bufnr, annotations_visible)
	ensure_modules()
	---@cast store -nil
	---@cast display -nil

	require("phantom")._ensure_initialized()

	-- ensure buffer is actually loaded with content
	if not vim.api.nvim_buf_is_loaded(bufnr) then
		return true
	end

	local valid, _ = utils.validate_buffer_for_bookmarks(bufnr)
	if not valid then
		return true
	end

	-- guard against concurrent restoration attempts
	if restored_buffers[bufnr] then
		return true
	end

	-- check if visuals already exist (don't double-restore)
	local extmarks = vim.api.nvim_buf_get_extmarks(bufnr, display.get_namespace(), 0, -1, { limit = 1 })
	if #extmarks > 0 then
		restored_buffers[bufnr] = true
		return true
	end

	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))
	if filepath == "" then
		return true
	end

	-- Find all bookmarks for this file
	local all_bookmarks = store.get_all_raw()
	local buffer_bookmarks = {}
	for _, bookmark in ipairs(all_bookmarks) do
		if bookmark.file == filepath then
			table.insert(buffer_bookmarks, bookmark)
		end
	end

	if #buffer_bookmarks == 0 then
		return true
	end

	local success = true
	for _, bookmark in ipairs(buffer_bookmarks) do
		local ok, err = pcall(restore_bookmark_display, bufnr, bookmark, annotations_visible)
		if ok then
			goto continue
		end

		-- debug level since race conditions are expected
		vim.notify(
			string.format("phantom.nvim: Failed to restore bookmark in %s: %s", bookmark.file, tostring(err)),
			vim.log.levels.DEBUG
		)
		success = false

		::continue::
	end

	restored_buffers[bufnr] = true
	return success
end

---@param bufnr number
function M.cleanup_buffer_tracking(bufnr)
	restored_buffers[bufnr] = nil
end

-- used when changing data_dir to allow buffers to be re-restored
function M.reset_tracking()
	restored_buffers = {}
end

-- diagnostic function to debug restoration issues
function M._debug_buffer(bufnr)
	ensure_modules()
	---@cast store -nil
	---@cast display -nil

	bufnr = bufnr or vim.api.nvim_get_current_buf()
	local lines = {}

	table.insert(lines, "=== phantom restoration debug ===")
	table.insert(lines, "bufnr: " .. bufnr)
	table.insert(lines, "buf_is_valid: " .. tostring(vim.api.nvim_buf_is_valid(bufnr)))
	table.insert(lines, "buf_is_loaded: " .. tostring(vim.api.nvim_buf_is_loaded(bufnr)))
	table.insert(lines, "buf_name: " .. vim.api.nvim_buf_get_name(bufnr))

	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))
	table.insert(lines, "normalized_path: " .. filepath)
	table.insert(lines, "restored_buffers[" .. bufnr .. "]: " .. tostring(restored_buffers[bufnr]))

	local valid, err = utils.validate_buffer_for_bookmarks(bufnr)
	table.insert(lines, "valid_for_bookmarks: " .. tostring(valid) .. (err and (" (" .. err .. ")") or ""))

	local extmarks = vim.api.nvim_buf_get_extmarks(bufnr, display.get_namespace(), 0, -1, {})
	table.insert(lines, "extmarks_count: " .. #extmarks)

	local all_bookmarks = store.get_all_raw()
	table.insert(lines, "total_bookmarks: " .. #all_bookmarks)

	local matched = 0
	for _, bm in ipairs(all_bookmarks) do
		if bm.file == filepath then
			matched = matched + 1
			table.insert(lines, string.format(
				"  match: line=%d note=%s extmark_id=%s ann_extmark_id=%s",
				bm.line, tostring(bm.note), tostring(bm.extmark_id), tostring(bm.annotation_extmark_id)
			))
		end
	end
	table.insert(lines, "matched_bookmarks: " .. matched)

	if matched == 0 and #all_bookmarks > 0 then
		table.insert(lines, "stored bookmark paths:")
		local seen = {}
		for _, bm in ipairs(all_bookmarks) do
			if not seen[bm.file] then
				seen[bm.file] = true
				table.insert(lines, "  " .. bm.file)
			end
		end
	end

	vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO)
end

return M
