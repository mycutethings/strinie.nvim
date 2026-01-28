---@toc_entry API Functions
---@tag phantom-api
---@text
--- # API Functions ~
---
--- All API functions are available through `require('phantom.api')`.
---
--- These functions provide the core functionality for managing bookmarks:
--- creating, navigating, annotating, and deleting bookmarks.

---@class ApiModule
---@field toggle_annotation fun(): boolean
---@field toggle_all_lines fun(): boolean
---@field are_annotations_visible fun(): boolean
---@field delete fun(): boolean
---@field get_bookmarks fun(): Bookmark[]
---@field has_bookmarks fun(): boolean
---@field load fun(): boolean
---@field restore_buffer_bookmarks fun(bufnr: number): boolean
---@field save fun(): boolean
---@field annotate fun(text?: string): boolean
---@field clear fun(): boolean
---@field clear_all fun(): boolean
---@field next fun(): boolean
---@field prev fun(): boolean
---@field delete_by_id fun(bookmark_id: string): boolean
---@field to_quickfix fun(opts?: QuickfixOpts): boolean
---@field yank_locations fun(opts?: SidekickOpts): boolean
---@field cleanup_buffer_tracking fun(bufnr: number)
---@field change_data_dir fun(new_dir: string|nil): boolean
---@field set_group fun(group_name: string|nil): boolean
---@field get_groups fun(): string[]
---@field clear_group fun(group_name: string|nil): boolean
---@field add_tag fun(tag: string): boolean
---@field remove_tag fun(tag: string): boolean
---@field get_tags fun(): string[]
---@field get_bookmarks_by_tag fun(tag: string): Bookmark[]
---@field next_in_group fun(group: string|nil): boolean
---@field prev_in_group fun(group: string|nil): boolean
---@field _reset_for_testing fun()

---@private
---@type ApiModule
---@diagnostic disable-next-line: missing-fields
local M = {}

local utils = require("phantom.utils")

---@private
---@type boolean
local _autosave_setup = false

---@private
---@type boolean
local _annotations_visible = true

---@private
---@type StoreModule|nil
local store = nil
---@private
---@type DisplayModule|nil
local display = nil
---@private
---@type PersistenceModule|nil
local persistence = nil
---@private
---@type NavigationModule|nil
local navigation = nil
---@private
---@type RestorationModule|nil
local restoration = nil
---@private
---@type SidekickModule|nil
local sidekick = nil
---@private
---@type HooksModule|nil
local hooks = nil

---@param fn function
---@param default_return any
---@return function
local function wrap_safe(fn, default_return)
	return function(...)
		local args = { ... }
		local ok, result = xpcall(function()
			return fn(unpack(args))
		end, debug.traceback)
		if not ok then
			vim.notify("phantom: " .. tostring(result), vim.log.levels.ERROR)
			return default_return
		end
		return result
	end
end

---@private
local function ensure_modules()
	if not store then
		store = require("phantom.store")
	end
	if not display then
		display = require("phantom.display")
	end
	if not persistence then
		persistence = require("phantom.persistence")
	end
	if not navigation then
		navigation = require("phantom.navigation")
	end
	if not restoration then
		restoration = require("phantom.restoration")
	end
	if not sidekick then
		sidekick = require("phantom.sidekick")
	end
	if not hooks then
		hooks = require("phantom.hooks")
	end
end

---@param bufnr number
---@param bookmark Bookmark
local function cleanup_bookmark_visuals(bufnr, bookmark)
	ensure_modules()
	---@cast display -nil

	if bookmark.annotation_extmark_id then
		display.hide_annotation(bufnr, bookmark.annotation_extmark_id)
	end

	if bookmark.extmark_id then
		display.delete_bookmark_mark(bufnr, bookmark.extmark_id)
		display.unplace_sign(bufnr, bookmark.extmark_id)
	end
end

---@param bufnr number
---@param filepath string
---@param line number
---@param note string|nil
---@return boolean
local function create_and_persist_bookmark(bufnr, filepath, line, note)
	ensure_modules()
	---@cast store -nil
	---@cast display -nil
	---@cast persistence -nil

	local new_bookmark, err = persistence.create_bookmark(filepath, line, note)
	if not new_bookmark then
		vim.notify("phantom.nvim: Failed to create bookmark: " .. (err or "unknown error"), vim.log.levels.ERROR)
		return false
	end

	local extmark_id = display.set_bookmark_mark(bufnr, new_bookmark)
	if not extmark_id then
		vim.notify("phantom.nvim: Failed to create extmark", vim.log.levels.ERROR)
		return false
	end

	new_bookmark.extmark_id = extmark_id

	if note then
		local annotation_extmark_id = display.show_annotation(bufnr, line, note)
		new_bookmark.annotation_extmark_id = annotation_extmark_id
	end

	display.place_sign(bufnr, line, extmark_id)
	store.add_bookmark(new_bookmark)

	local save_ok = store.save()
	if not save_ok then
		store.remove_bookmark(new_bookmark)

		if new_bookmark.annotation_extmark_id then
			display.hide_annotation(bufnr, new_bookmark.annotation_extmark_id)
		end
		display.delete_bookmark_mark(bufnr, extmark_id)
		display.unplace_sign(bufnr, extmark_id)
		vim.notify("phantom.nvim: Failed to save bookmarks", vim.log.levels.ERROR)
		return false
	end

	---@cast hooks -nil
	hooks.emit("bookmark_created", {
		bookmark = new_bookmark,
		bufnr = bufnr,
		file = filepath,
		line = line,
	})

	return true
end

---@param bufnr number
---@param line number
---@param bookmark Bookmark
---@param new_note string
---@return boolean
local function update_bookmark_annotation(bufnr, line, bookmark, new_note)
	ensure_modules()
	---@cast store -nil
	---@cast display -nil

	local old_note = bookmark.note
	local old_annotation_extmark_id = bookmark.annotation_extmark_id

	if old_annotation_extmark_id then
		display.hide_annotation(bufnr, old_annotation_extmark_id)
	end

	local new_extmark_id = display.show_annotation(bufnr, line, new_note)
	bookmark.note = new_note
	bookmark.annotation_extmark_id = new_extmark_id

	local save_ok = store.save()
	if not save_ok then
		bookmark.note = old_note
		bookmark.annotation_extmark_id = old_annotation_extmark_id
		if new_extmark_id then
			display.hide_annotation(bufnr, new_extmark_id)
		end

		if old_annotation_extmark_id then
			bookmark.annotation_extmark_id = display.show_annotation(bufnr, line, old_note or "")
		end

		vim.notify("phantom.nvim: Failed to save bookmarks after annotation update", vim.log.levels.ERROR)
		return false
	end

	---@cast hooks -nil
	hooks.emit("bookmark_updated", {
		bookmark = bookmark,
		bufnr = bufnr,
		old_note = old_note,
		new_note = new_note,
	})

	return true
end

---@return boolean
function M.toggle_annotation()
	ensure_modules()
	---@cast store -nil
	---@cast display -nil

	require("phantom")._ensure_initialized()

	-- Set up autosave autocmds after first bookmark is created
	if not _autosave_setup then
		require("phantom").setup_autocmds()
		_autosave_setup = true
	end

	local bufnr = vim.api.nvim_get_current_buf()

	local valid, error_msg = utils.validate_buffer_for_bookmarks(bufnr)
	if not valid then
		vim.notify("phantom.nvim: " .. error_msg, vim.log.levels.WARN)
		return false
	end

	local cursor = vim.api.nvim_win_get_cursor(0)
	local line = cursor[1] -- 1-based line number
	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))

	-- Check if a bookmark exists at this line
	local existing_bookmark, _ = store.get_bookmark_at_line(filepath, line)
	if not existing_bookmark then
		vim.notify("phantom.nvim: No bookmark on this line", vim.log.levels.INFO)
		return false
	end

	-- no note = nothing to toggle, leave sign alone
	if not existing_bookmark.note then
		return true
	end

	if existing_bookmark.annotation_extmark_id then
		display.hide_annotation(bufnr, existing_bookmark.annotation_extmark_id)
		existing_bookmark.annotation_extmark_id = nil
	else
		local extmark_id = display.show_annotation(bufnr, line, existing_bookmark.note)
		existing_bookmark.annotation_extmark_id = extmark_id
	end

	return true
end

-- returns new visibility state
---@return boolean
function M.toggle_all_lines()
	ensure_modules()
	---@cast store -nil
	---@cast display -nil

	_annotations_visible = not _annotations_visible

	local bookmarks = store.get_all_raw()
	for _, bookmark in ipairs(bookmarks) do
		if not bookmark.note then
			goto continue
		end

		local bufnr = vim.fn.bufnr(bookmark.file)
		if bufnr == -1 or not vim.api.nvim_buf_is_valid(bufnr) then
			goto continue
		end

		-- extmark position is authoritative, persisted line may be stale
		local current_line = nil
		if bookmark.extmark_id then
			current_line = display.get_extmark_line(bufnr, bookmark.extmark_id)
		end
		if not current_line then
			current_line = bookmark.line
		end

		local line_count = vim.api.nvim_buf_line_count(bufnr)
		if current_line < 1 or current_line > line_count then
			goto continue
		end

		if _annotations_visible then
			local needs_update = true
			if bookmark.annotation_extmark_id then
				local annotation_line = display.get_extmark_line(bufnr, bookmark.annotation_extmark_id)
				if annotation_line == current_line then
					needs_update = false
				else
					display.hide_annotation(bufnr, bookmark.annotation_extmark_id)
				end
			end

			if needs_update then
				local ok, extmark_id = pcall(display.show_annotation, bufnr, current_line, bookmark.note)
				if ok then
					bookmark.annotation_extmark_id = extmark_id
				end
			end
		else
			if bookmark.annotation_extmark_id then
				display.hide_annotation(bufnr, bookmark.annotation_extmark_id)
				bookmark.annotation_extmark_id = nil
			end
		end

		::continue::
	end

	return _annotations_visible
end

---@return boolean
function M.are_annotations_visible()
	return _annotations_visible
end

---@return boolean
function M.delete()
	ensure_modules()
	---@cast store -nil

	require("phantom")._ensure_initialized()

	local bufnr = vim.api.nvim_get_current_buf()

	local valid, error_msg = utils.validate_buffer_for_bookmarks(bufnr)
	if not valid then
		vim.notify("phantom.nvim: " .. error_msg, vim.log.levels.WARN)
		return false
	end

	local cursor = vim.api.nvim_win_get_cursor(0)
	local line = cursor[1]
	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))

	local existing_bookmark, _ = store.get_bookmark_at_line(filepath, line)
	if not existing_bookmark then
		vim.notify("phantom.nvim: No bookmark on this line", vim.log.levels.INFO)
		return false
	end

	cleanup_bookmark_visuals(bufnr, existing_bookmark)
	store.remove_bookmark(existing_bookmark)

	local save_ok = store.save()
	if not save_ok then
		vim.notify("phantom.nvim: Failed to save bookmarks after removal", vim.log.levels.ERROR)
		return false
	end

	---@cast hooks -nil
	hooks.emit("bookmark_deleted", {
		bookmark = existing_bookmark,
		bufnr = bufnr,
		file = filepath,
		line = line,
	})

	vim.notify("phantom.nvim: Bookmark deleted", vim.log.levels.INFO)
	return true
end

-- creates bookmark if needed, updates if exists, empty input cancels
---@param text? string
---@return boolean
function M.annotate(text)
	ensure_modules()
	---@cast store -nil

	require("phantom")._ensure_initialized()

	if not _autosave_setup then
		require("phantom").setup_autocmds()
		_autosave_setup = true
	end

	local bufnr = vim.api.nvim_get_current_buf()

	local valid, error_msg = utils.validate_buffer_for_bookmarks(bufnr)
	if not valid then
		vim.notify("phantom.nvim: " .. error_msg, vim.log.levels.WARN)
		return false
	end

	local cursor = vim.api.nvim_win_get_cursor(0)
	local line = cursor[1]

	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))

	local existing_bookmark, _ = store.get_bookmark_at_line(filepath, line)

	local annotation = text
	if not annotation then
		local default_text = existing_bookmark and existing_bookmark.note or ""
		annotation = vim.fn.input({
			prompt = " Annotation: ",
			default = default_text,
		})
		vim.api.nvim_echo({ { "" } }, false, {})
	end

	if annotation == "" then
		return false
	end

	if existing_bookmark then
		local success = update_bookmark_annotation(bufnr, line, existing_bookmark, annotation)
		if success then
			vim.notify("phantom.nvim: Annotation updated", vim.log.levels.INFO)
		end
		return success
	end

	local success = create_and_persist_bookmark(bufnr, filepath, line, annotation)
	if success then
		vim.notify("phantom.nvim: Annotation created", vim.log.levels.INFO)
	end
	return success
end

---@return boolean
function M.clear()
	ensure_modules()
	---@cast store -nil

	local current_file = utils.normalize_filepath(vim.fn.expand("%"))

	if current_file == "" then
		vim.notify("phantom.nvim: No file in current buffer", vim.log.levels.WARN)
		return false
	end

	local bookmarks = store.get_all_raw()
	local file_bookmarks = {}
	for _, bookmark in ipairs(bookmarks) do
		if bookmark.file == current_file then
			table.insert(file_bookmarks, bookmark)
		end
	end

	if #file_bookmarks == 0 then
		vim.notify("phantom.nvim: No bookmarks to clear in current file", vim.log.levels.INFO)
		return true
	end

	local bufnr = vim.api.nvim_get_current_buf()

	for _, bookmark in ipairs(file_bookmarks) do
		cleanup_bookmark_visuals(bufnr, bookmark)
	end

	store.clear_file_bookmarks(current_file)

	local save_ok = store.save()

	if save_ok then
		---@cast hooks -nil
		for _, bookmark in ipairs(file_bookmarks) do
			hooks.emit("bookmark_deleted", {
				bookmark = bookmark,
				bufnr = bufnr,
				file = bookmark.file,
				line = bookmark.line,
			})
		end
		local count = #file_bookmarks
		vim.notify(string.format("phantom.nvim: Cleared %d bookmark(s) from current file", count), vim.log.levels.INFO)
		return true
	else
		vim.notify("phantom.nvim: Failed to save after clearing bookmarks", vim.log.levels.ERROR)
		return false
	end
end

-- shows confirmation prompt
---@return boolean
function M.clear_all()
	ensure_modules()
	---@cast store -nil

	if not store.has_bookmarks() then
		vim.notify("phantom.nvim: No bookmarks to clear", vim.log.levels.INFO)
		return true
	end

	local choice = vim.fn.confirm("Clear all bookmarks in the CWD?", "&Yes\n&No", 2)

	-- confirm returns 2 for no, 0 for cancelled
	if choice ~= 1 then
		vim.notify("phantom.nvim: Clear all cancelled", vim.log.levels.INFO)
		return false
	end

	local bookmarks = store.get_all_raw()
	--- @type table<string, Bookmark[]>
	local grouped_bookmarks = {}
	for _, bookmark in ipairs(bookmarks) do
		if not grouped_bookmarks[bookmark.file] then
			grouped_bookmarks[bookmark.file] = {}
		end
		table.insert(grouped_bookmarks[bookmark.file], bookmark)
	end

	for file_path, file_bookmarks in pairs(grouped_bookmarks) do
		local bufnr = vim.fn.bufnr(file_path)
		if bufnr == -1 or not vim.api.nvim_buf_is_valid(bufnr) then
			goto continue
		end

		for _, bookmark in ipairs(file_bookmarks) do
			cleanup_bookmark_visuals(bufnr, bookmark)
		end

		::continue::
	end

	local count = #bookmarks
	store.clear_all_bookmarks()

	local save_ok = store.save()

	if save_ok then
		---@cast hooks -nil
		for file_path, file_bookmarks in pairs(grouped_bookmarks) do
			local bufnr = vim.fn.bufnr(file_path)
			for _, bookmark in ipairs(file_bookmarks) do
				hooks.emit("bookmark_deleted", {
					bookmark = bookmark,
					bufnr = bufnr ~= -1 and bufnr or nil,
					file = bookmark.file,
					line = bookmark.line,
				})
			end
		end
		vim.notify(string.format("phantom.nvim: Cleared all %d bookmark(s)", count), vim.log.levels.INFO)
		return true
	else
		vim.notify("phantom.nvim: Failed to save after clearing all bookmarks", vim.log.levels.ERROR)
		return false
	end
end

---@param bookmark_id string
---@return boolean
function M.delete_by_id(bookmark_id)
	ensure_modules()
	---@cast store -nil

	local bookmark, _ = store.find_by_id(bookmark_id)
	if not bookmark then
		vim.notify("phantom.nvim: Bookmark not found", vim.log.levels.WARN)
		return false
	end

	local bufnr, err = utils.ensure_buffer_for_file(bookmark.file)
	if not bufnr then
		vim.notify("phantom.nvim: " .. (err or "unknown error"), vim.log.levels.ERROR)
		return false
	end

	cleanup_bookmark_visuals(bufnr, bookmark)
	store.remove_bookmark(bookmark)

	local save_ok = store.save()
	if not save_ok then
		vim.notify("phantom.nvim: Failed to save bookmarks after deletion", vim.log.levels.ERROR)
		return false
	end

	---@cast hooks -nil
	hooks.emit("bookmark_deleted", {
		bookmark = bookmark,
		bufnr = bufnr,
		file = bookmark.file,
		line = bookmark.line,
	})

	return true
end

---@param opts? QuickfixOpts
---@return boolean
function M.to_quickfix(opts)
	ensure_modules()
	---@cast store -nil

	local items = store.get_quickfix_items(opts)
	if #items == 0 then
		vim.notify("phantom.nvim: No bookmarks to add to quickfix", vim.log.levels.INFO)
		return false
	end

	local title = (opts and opts.current_buffer) and "Phantom (buffer)" or "Phantom"

	vim.fn.setqflist({}, " ", {
		title = title,
		items = items,
	})

	utils.toggle_quickfix()

	return true
end

-- copies sidekick-formatted locations to unnamedplus register
---@param opts? SidekickOpts
---@return boolean
function M.yank_locations(opts)
	ensure_modules()
	opts = opts or {}

	---@cast sidekick -nil
	local locations = sidekick.get_locations(opts)

	if locations == "" then
		vim.notify("No bookmarks to yank", vim.log.levels.WARN)
		return false
	end

	vim.fn.setreg("+", locations)

	local count = select(2, locations:gsub("\n", "\n")) + 1
	vim.notify(string.format("Yanked %d bookmark location(s) to clipboard", count), vim.log.levels.INFO)

	return true
end

---@return Bookmark[]
function M.get_bookmarks()
	ensure_modules()
	---@cast store -nil
	return store.get_bookmarks()
end

---@return boolean
function M.has_bookmarks()
	ensure_modules()
	---@cast store -nil
	return store.has_bookmarks()
end

---@return boolean
function M.load()
	ensure_modules()
	---@cast store -nil
	return store.load()
end

---@return boolean
function M.save()
	ensure_modules()
	---@cast store -nil
	return store.save()
end

---@return boolean
function M.next()
	ensure_modules()
	---@cast navigation -nil
	return navigation.next()
end

---@return boolean
function M.prev()
	ensure_modules()
	---@cast navigation -nil
	return navigation.prev()
end

-- called automatically when buffers are opened
---@param bufnr number
---@return boolean
function M.restore_buffer_bookmarks(bufnr)
	ensure_modules()
	---@cast restoration -nil
	return restoration.restore_buffer_bookmarks(bufnr, _annotations_visible)
end

---@param bufnr number
function M.cleanup_buffer_tracking(bufnr)
	ensure_modules()
	---@cast restoration -nil
	restoration.cleanup_buffer_tracking(bufnr)
end

-- saves to old dir, clears visuals, loads from new location
---@param new_dir string|nil
---@return boolean
function M.change_data_dir(new_dir)
	ensure_modules()
	---@cast store -nil
	---@cast display -nil
	---@cast persistence -nil
	---@cast restoration -nil

	store.save()

	-- Clear visuals from all loaded buffers
	for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_loaded(bufnr) and vim.api.nvim_buf_is_valid(bufnr) then
			display.clear_buffer_marks(bufnr)
			display.clear_buffer_signs(bufnr)
		end
	end

	-- Clear restoration tracking so buffers can be re-restored
	restoration.reset_tracking()

	-- Set new data_dir in persistence
	persistence.set_data_dir(new_dir)

	-- Reset store and reload from new location
	store.reload()

	-- Restore visuals for all loaded buffers
	for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_loaded(bufnr) and vim.api.nvim_buf_is_valid(bufnr) then
			restoration.restore_buffer_bookmarks(bufnr, _annotations_visible)
		end
	end

	return true
end

-- pass nil to remove from group (move to default)
---@param group_name string|nil
---@return boolean
function M.set_group(group_name)
	ensure_modules()
	---@cast store -nil

	local bufnr = vim.api.nvim_get_current_buf()
	local cursor = vim.api.nvim_win_get_cursor(0)
	local line = cursor[1]
	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))

	local bookmark, _ = store.get_bookmark_at_line(filepath, line)
	if not bookmark then
		vim.notify("phantom.nvim: No bookmark on this line", vim.log.levels.INFO)
		return false
	end

	local old_group = bookmark.group
	bookmark.group = group_name

	-- must rebuild indexes when group changes
	store.remove_bookmark(bookmark)
	store.add_bookmark(bookmark)

	local save_ok = store.save()
	if not save_ok then
		bookmark.group = old_group
		store.remove_bookmark(bookmark)
		store.add_bookmark(bookmark)
		vim.notify("phantom.nvim: Failed to save after group change", vim.log.levels.ERROR)
		return false
	end

	---@cast hooks -nil
	hooks.emit("bookmark_updated", {
		bookmark = bookmark,
		bufnr = bufnr,
		old_group = old_group,
		new_group = group_name,
	})

	local msg = group_name and ("Group set to: " .. group_name) or "Removed from group"
	vim.notify("phantom.nvim: " .. msg, vim.log.levels.INFO)
	return true
end

---@return string[]
function M.get_groups()
	ensure_modules()
	---@cast store -nil
	return store.get_all_groups()
end

-- pass nil to clear default group
---@param group_name string|nil
---@return boolean
function M.clear_group(group_name)
	ensure_modules()
	---@cast store -nil
	---@cast display -nil

	local group_bookmarks = store.get_bookmarks_by_group(group_name)
	if #group_bookmarks == 0 then
		local name = group_name or "default"
		vim.notify("phantom.nvim: No bookmarks in group '" .. name .. "'", vim.log.levels.INFO)
		return true
	end

	for _, bookmark in ipairs(group_bookmarks) do
		local bufnr = vim.fn.bufnr(bookmark.file)
		if bufnr ~= -1 and vim.api.nvim_buf_is_valid(bufnr) then
			cleanup_bookmark_visuals(bufnr, bookmark)
		end
		store.remove_bookmark(bookmark)
	end

	local save_ok = store.save()
	if not save_ok then
		vim.notify("phantom.nvim: Failed to save after clearing group", vim.log.levels.ERROR)
		return false
	end

	---@cast hooks -nil
	for _, bookmark in ipairs(group_bookmarks) do
		local bufnr = vim.fn.bufnr(bookmark.file)
		hooks.emit("bookmark_deleted", {
			bookmark = bookmark,
			bufnr = bufnr ~= -1 and bufnr or nil,
			file = bookmark.file,
			line = bookmark.line,
		})
	end

	local name = group_name or "default"
	vim.notify(string.format("phantom.nvim: Cleared %d bookmark(s) from group '%s'", #group_bookmarks, name), vim.log.levels.INFO)
	return true
end

---@param tag string
---@return boolean
function M.add_tag(tag)
	ensure_modules()
	---@cast store -nil

	if type(tag) ~= "string" or tag == "" then
		vim.notify("phantom.nvim: Tag must be a non-empty string", vim.log.levels.ERROR)
		return false
	end

	local bufnr = vim.api.nvim_get_current_buf()
	local cursor = vim.api.nvim_win_get_cursor(0)
	local line = cursor[1]
	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))

	local bookmark, _ = store.get_bookmark_at_line(filepath, line)
	if not bookmark then
		vim.notify("phantom.nvim: No bookmark on this line", vim.log.levels.INFO)
		return false
	end

	if bookmark.tags then
		for _, existing in ipairs(bookmark.tags) do
			if existing == tag then
				vim.notify("phantom.nvim: Tag '" .. tag .. "' already exists", vim.log.levels.INFO)
				return true
			end
		end
	end

	local old_tags = bookmark.tags and vim.deepcopy(bookmark.tags) or nil

	-- must rebuild indexes when tags change
	store.remove_bookmark(bookmark)
	bookmark.tags = bookmark.tags or {}
	table.insert(bookmark.tags, tag)
	store.add_bookmark(bookmark)

	local save_ok = store.save()
	if not save_ok then
		store.remove_bookmark(bookmark)
		bookmark.tags = old_tags
		store.add_bookmark(bookmark)
		vim.notify("phantom.nvim: Failed to save after adding tag", vim.log.levels.ERROR)
		return false
	end

	---@cast hooks -nil
	hooks.emit("bookmark_updated", {
		bookmark = bookmark,
		bufnr = bufnr,
		old_tags = old_tags,
		new_tags = bookmark.tags,
	})

	vim.notify("phantom.nvim: Tag '" .. tag .. "' added", vim.log.levels.INFO)
	return true
end

---@param tag string
---@return boolean
function M.remove_tag(tag)
	ensure_modules()
	---@cast store -nil

	if type(tag) ~= "string" or tag == "" then
		vim.notify("phantom.nvim: Tag must be a non-empty string", vim.log.levels.ERROR)
		return false
	end

	local bufnr = vim.api.nvim_get_current_buf()
	local cursor = vim.api.nvim_win_get_cursor(0)
	local line = cursor[1]
	local filepath = utils.normalize_filepath(vim.api.nvim_buf_get_name(bufnr))

	local bookmark, _ = store.get_bookmark_at_line(filepath, line)
	if not bookmark then
		vim.notify("phantom.nvim: No bookmark on this line", vim.log.levels.INFO)
		return false
	end

	if not bookmark.tags then
		vim.notify("phantom.nvim: Bookmark has no tags", vim.log.levels.INFO)
		return true
	end

	local found_idx = nil
	for i, existing in ipairs(bookmark.tags) do
		if existing == tag then
			found_idx = i
			break
		end
	end

	if not found_idx then
		vim.notify("phantom.nvim: Tag '" .. tag .. "' not found", vim.log.levels.INFO)
		return true
	end

	local old_tags = vim.deepcopy(bookmark.tags)

	-- must rebuild indexes when tags change
	store.remove_bookmark(bookmark)
	table.remove(bookmark.tags, found_idx)
	if #bookmark.tags == 0 then
		bookmark.tags = nil
	end
	store.add_bookmark(bookmark)

	local save_ok = store.save()
	if not save_ok then
		store.remove_bookmark(bookmark)
		bookmark.tags = old_tags
		store.add_bookmark(bookmark)
		vim.notify("phantom.nvim: Failed to save after removing tag", vim.log.levels.ERROR)
		return false
	end

	---@cast hooks -nil
	hooks.emit("bookmark_updated", {
		bookmark = bookmark,
		bufnr = bufnr,
		old_tags = old_tags,
		new_tags = bookmark.tags,
	})

	vim.notify("phantom.nvim: Tag '" .. tag .. "' removed", vim.log.levels.INFO)
	return true
end

---@return string[]
function M.get_tags()
	ensure_modules()
	---@cast store -nil
	return store.get_all_tags()
end

---@param tag string
---@return Bookmark[]
function M.get_bookmarks_by_tag(tag)
	ensure_modules()
	---@cast store -nil
	return store.get_bookmarks_by_tag(tag)
end

-- navigates across files, wraps around, nil for default group
---@param group string|nil
---@return boolean
function M.next_in_group(group)
	ensure_modules()
	---@cast navigation -nil
	return navigation.next_in_group(group)
end

-- navigates across files, wraps around, nil for default group
---@param group string|nil
---@return boolean
function M.prev_in_group(group)
	ensure_modules()
	---@cast navigation -nil
	return navigation.prev_in_group(group)
end

---@private
function M._reset_for_testing()
	ensure_modules()
	---@cast store -nil
	store._reset_for_testing()
	_autosave_setup = false
	_annotations_visible = true
end

-- exception-safe wrappers for public api
M.toggle_annotation = wrap_safe(M.toggle_annotation, false)
M.toggle_all_lines = wrap_safe(M.toggle_all_lines, false)
M.delete = wrap_safe(M.delete, false)
M.annotate = wrap_safe(M.annotate, false)
M.clear = wrap_safe(M.clear, false)
M.clear_all = wrap_safe(M.clear_all, false)
M.delete_by_id = wrap_safe(M.delete_by_id, false)
M.to_quickfix = wrap_safe(M.to_quickfix, false)
M.yank_locations = wrap_safe(M.yank_locations, false)
M.next = wrap_safe(M.next, false)
M.prev = wrap_safe(M.prev, false)
M.load = wrap_safe(M.load, false)
M.save = wrap_safe(M.save, false)
M.change_data_dir = wrap_safe(M.change_data_dir, false)
M.set_group = wrap_safe(M.set_group, false)
M.clear_group = wrap_safe(M.clear_group, false)
M.add_tag = wrap_safe(M.add_tag, false)
M.remove_tag = wrap_safe(M.remove_tag, false)
M.next_in_group = wrap_safe(M.next_in_group, false)
M.prev_in_group = wrap_safe(M.prev_in_group, false)

return M
