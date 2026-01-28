---@class StoreModule
---@field get_bookmarks fun(): Bookmark[]
---@field has_bookmarks fun(): boolean
---@field load fun(): boolean
---@field reload fun()
---@field save fun(): boolean
---@field get_quickfix_items fun(opts?: QuickfixOpts): QuickfixItem[]
---@field find_by_id fun(bookmark_id: string): Bookmark|nil, number|nil
---@field get_bookmark_at_line fun(filepath: string, line: number): Bookmark|nil, number|nil
---@field get_sorted_bookmarks_for_file fun(filepath: string): Bookmark[]
---@field add_bookmark fun(bookmark: Bookmark)
---@field remove_bookmark fun(bookmark: Bookmark): boolean
---@field remove_bookmark_at_index fun(index: number): Bookmark|nil
---@field clear_file_bookmarks fun(filepath: string): Bookmark[]
---@field clear_all_bookmarks fun(): number
---@field get_all_raw fun(): Bookmark[]
---@field get_bookmarks_by_group fun(group: string|nil): Bookmark[]
---@field get_bookmarks_by_tag fun(tag: string): Bookmark[]
---@field get_all_groups fun(): string[]
---@field get_all_tags fun(): string[]
---@field _reset_for_testing fun()

---@type StoreModule
---@diagnostic disable-next-line: missing-fields
local M = {}

---@class QuickfixOpts
---@field current_buffer? boolean If true, only include bookmarks from the current buffer
---@field append_annotations? boolean If true, include annotations in quickfix text

---@class QuickfixItem
---@field filename string
---@field lnum integer
---@field col integer
---@field text string

local utils = require("phantom.utils")

---@private
---@type Bookmark[]
local bookmarks = {}

---@private
---@type table<string, Bookmark[]>
local bookmarks_by_file = {}

---@private
---@type table<string, Bookmark[]>
local bookmarks_by_group = {}

---@private
---@type table<string, Bookmark[]>
local bookmarks_by_tag = {}

---@private
---@type boolean
local _loaded = false

---@private
---@type PersistenceModule|nil
local persistence = nil

---@private
local function ensure_persistence()
	if not persistence then
		persistence = require("phantom.persistence")
	end
end

---@param bookmark Bookmark
local function add_to_file_index(bookmark)
	if not bookmarks_by_file[bookmark.file] then
		bookmarks_by_file[bookmark.file] = {}
	end

	local file_bookmarks = bookmarks_by_file[bookmark.file]

	-- binary search for sorted insertion
	local left, right = 1, #file_bookmarks
	local insert_pos = #file_bookmarks + 1

	while left <= right do
		local mid = math.floor((left + right) / 2)
		if file_bookmarks[mid].line < bookmark.line then
			left = mid + 1
		else
			insert_pos = mid
			right = mid - 1
		end
	end

	table.insert(file_bookmarks, insert_pos, bookmark)
end

---@param bookmark Bookmark
local function remove_from_file_index(bookmark)
	local file_bookmarks = bookmarks_by_file[bookmark.file]
	if not file_bookmarks then
		return
	end

	for i, bm in ipairs(file_bookmarks) do
		if bm.id == bookmark.id then
			table.remove(file_bookmarks, i)
			if #file_bookmarks == 0 then
				bookmarks_by_file[bookmark.file] = nil
			end
			break
		end
	end
end

---@param filepath string
local function clear_file_from_index(filepath)
	bookmarks_by_file[filepath] = nil
end

---@param bookmark Bookmark
local function add_to_group_index(bookmark)
	local group = bookmark.group or "__default__"
	if not bookmarks_by_group[group] then
		bookmarks_by_group[group] = {}
	end
	table.insert(bookmarks_by_group[group], bookmark)
end

---@param bookmark Bookmark
local function remove_from_group_index(bookmark)
	local group = bookmark.group or "__default__"
	local group_bookmarks = bookmarks_by_group[group]
	if not group_bookmarks then
		return
	end

	for i, bm in ipairs(group_bookmarks) do
		if bm.id == bookmark.id then
			table.remove(group_bookmarks, i)
			if #group_bookmarks == 0 then
				bookmarks_by_group[group] = nil
			end
			break
		end
	end
end

---@param bookmark Bookmark
local function add_to_tag_index(bookmark)
	if not bookmark.tags then
		return
	end
	for _, tag in ipairs(bookmark.tags) do
		if not bookmarks_by_tag[tag] then
			bookmarks_by_tag[tag] = {}
		end
		table.insert(bookmarks_by_tag[tag], bookmark)
	end
end

---@param bookmark Bookmark
local function remove_from_tag_index(bookmark)
	if not bookmark.tags then
		return
	end
	for _, tag in ipairs(bookmark.tags) do
		local tag_bookmarks = bookmarks_by_tag[tag]
		if tag_bookmarks then
			for i, bm in ipairs(tag_bookmarks) do
				if bm.id == bookmark.id then
					table.remove(tag_bookmarks, i)
					if #tag_bookmarks == 0 then
						bookmarks_by_tag[tag] = nil
					end
					break
				end
			end
		end
	end
end

local function rebuild_file_index()
	bookmarks_by_file = {}

	for _, bookmark in ipairs(bookmarks) do
		add_to_file_index(bookmark)
	end
end

local function rebuild_all_indexes()
	bookmarks_by_file = {}
	bookmarks_by_group = {}
	bookmarks_by_tag = {}

	for _, bookmark in ipairs(bookmarks) do
		add_to_file_index(bookmark)
		add_to_group_index(bookmark)
		add_to_tag_index(bookmark)
	end
end

local function ensure_loaded()
	if not _loaded then
		M.load()
	end
end

---@param bookmark_id string
---@return Bookmark|nil
---@return number|nil index
function M.find_by_id(bookmark_id)
	ensure_loaded()
	for i, bm in ipairs(bookmarks) do
		if bm.id == bookmark_id then
			return bm, i
		end
	end
	return nil, nil
end

---@param filepath string
---@param line number
---@return Bookmark|nil
---@return number|nil index
function M.get_bookmark_at_line(filepath, line)
	ensure_loaded()

	if filepath == "" then
		return nil, nil
	end

	for i, bookmark in ipairs(bookmarks) do
		if bookmark.file == filepath and bookmark.line == line then
			return bookmark, i
		end
	end

	return nil, nil
end

-- o(1) lookup from file-based index (already sorted)
---@param filepath string
---@return Bookmark[]
function M.get_sorted_bookmarks_for_file(filepath)
	ensure_loaded()
	return bookmarks_by_file[filepath] or {}
end

---@return Bookmark[]
function M.get_bookmarks()
	ensure_loaded()
	return vim.deepcopy(bookmarks)
end

---@param opts? QuickfixOpts
---@return QuickfixItem[]
function M.get_quickfix_items(opts)
	ensure_loaded()

	opts = opts or {}

	local append_annotations = opts.append_annotations
	if append_annotations == nil then
		append_annotations = true
	end
	local current_buffer = opts.current_buffer or false

	-- copy to avoid mutating store order
	local active_bookmarks = {}
	for _, bookmark in ipairs(bookmarks) do
		table.insert(active_bookmarks, bookmark)
	end

	if current_buffer then
		local current_file = utils.normalize_filepath(vim.api.nvim_buf_get_name(0))
		if current_file == "" then
			return {}
		end

		local filtered = {}
		for _, bookmark in ipairs(active_bookmarks) do
			if bookmark.file == current_file then
				table.insert(filtered, bookmark)
			end
		end
		active_bookmarks = filtered
	end

	if #active_bookmarks == 0 then
		return {}
	end

	table.sort(active_bookmarks, function(a, b)
		if a.file == b.file then
			return a.line < b.line
		end
		return a.file < b.file
	end)

	local items = {}
	for _, bookmark in ipairs(active_bookmarks) do
		local text = "Phantom bookmark"
		if append_annotations and bookmark.note and bookmark.note ~= "" then
			text = bookmark.note
		end

		table.insert(items, {
			filename = bookmark.file, -- absolute path works best for quickfix
			lnum = bookmark.line,
			col = 1,
			text = text,
		})
	end

	return items
end

-- raw reference - modifications affect internal state
---@return Bookmark[]
function M.get_all_raw()
	ensure_loaded()
	return bookmarks
end

---@return boolean
function M.has_bookmarks()
	ensure_loaded()
	return #bookmarks > 0
end

---@return boolean
function M.load()
	if _loaded then
		return true
	end

	ensure_persistence()
	---@cast persistence -nil
	local loaded_bookmarks = persistence.load_bookmarks()
	if loaded_bookmarks then
		bookmarks = loaded_bookmarks
		rebuild_all_indexes()
	end
	_loaded = true

	return true
end

function M.reload()
	bookmarks = {}
	bookmarks_by_file = {}
	bookmarks_by_group = {}
	bookmarks_by_tag = {}
	_loaded = false
	M.load()
end

---@return boolean
function M.save()
	ensure_persistence()
	---@cast persistence -nil
	local success = persistence.save_bookmarks(bookmarks)
	return success
end

---@param bookmark Bookmark
function M.add_bookmark(bookmark)
	ensure_loaded()
	table.insert(bookmarks, bookmark)
	add_to_file_index(bookmark)
	add_to_group_index(bookmark)
	add_to_tag_index(bookmark)
end

---@param bookmark Bookmark
---@return boolean
function M.remove_bookmark(bookmark)
	ensure_loaded()
	for i, bm in ipairs(bookmarks) do
		if bm.id == bookmark.id then
			table.remove(bookmarks, i)
			remove_from_file_index(bookmark)
			remove_from_group_index(bookmark)
			remove_from_tag_index(bookmark)
			return true
		end
	end
	return false
end

---@param index number
---@return Bookmark|nil
function M.remove_bookmark_at_index(index)
	ensure_loaded()
	if index < 1 or index > #bookmarks then
		return nil
	end
	local bookmark = table.remove(bookmarks, index)
	if bookmark then
		remove_from_file_index(bookmark)
		remove_from_group_index(bookmark)
		remove_from_tag_index(bookmark)
	end
	return bookmark
end

---@param filepath string
---@return Bookmark[]
function M.clear_file_bookmarks(filepath)
	ensure_loaded()
	local removed = {}
	local indices_to_remove = {}

	for i, bookmark in ipairs(bookmarks) do
		if bookmark.file == filepath then
			table.insert(removed, bookmark)
			table.insert(indices_to_remove, i)
		end
	end

	-- reverse order avoids index shifting
	for i = #indices_to_remove, 1, -1 do
		table.remove(bookmarks, indices_to_remove[i])
	end

	clear_file_from_index(filepath)

	return removed
end

---@return number
function M.clear_all_bookmarks()
	ensure_loaded()
	local count = #bookmarks
	bookmarks = {}
	bookmarks_by_file = {}
	bookmarks_by_group = {}
	bookmarks_by_tag = {}
	return count
end

-- pass nil for default group (no group set)
---@param group string|nil
---@return Bookmark[]
function M.get_bookmarks_by_group(group)
	ensure_loaded()
	local key = group or "__default__"
	local group_bookmarks = bookmarks_by_group[key] or {}
	return vim.deepcopy(group_bookmarks)
end

---@param tag string
---@return Bookmark[]
function M.get_bookmarks_by_tag(tag)
	ensure_loaded()
	if type(tag) ~= "string" or tag == "" then
		return {}
	end
	local tag_bookmarks = bookmarks_by_tag[tag] or {}
	return vim.deepcopy(tag_bookmarks)
end

-- returns groups alphabetically, excludes "__default__"
---@return string[]
function M.get_all_groups()
	ensure_loaded()
	local groups = {}
	for group, _ in pairs(bookmarks_by_group) do
		if group ~= "__default__" then
			table.insert(groups, group)
		end
	end
	table.sort(groups)
	return groups
end

---@return string[]
function M.get_all_tags()
	ensure_loaded()
	local tags = {}
	for tag, _ in pairs(bookmarks_by_tag) do
		table.insert(tags, tag)
	end
	table.sort(tags)
	return tags
end

---@private
function M._reset_for_testing()
	bookmarks = {}
	bookmarks_by_file = {}
	bookmarks_by_group = {}
	bookmarks_by_tag = {}
	_loaded = true -- prevent auto-loading from disk
end

return M
