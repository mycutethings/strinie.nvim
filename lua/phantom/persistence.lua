---@toc_entry Bookmark Structure
---@tag phantom-bookmark
---@tag Bookmark
---@text
--- # Bookmark Structure ~
---
--- Bookmarks are stored as tables with the following fields:

--- Bookmark data structure.
---
--- Represents a single bookmark in phantom.nvim.
---
---@class Bookmark
---@field file string Absolute path to the bookmarked file
---@field line number 1-based line number of the bookmark
---@field note string|nil Optional annotation text displayed as virtual text
---@field id string Unique bookmark identifier (auto-generated)
---@field group string|nil Optional group name for organization (exclusive category)
---@field tags string[]|nil Optional tags for multi-label organization
---@field extmark_id number|nil Extmark ID for line tracking (internal)
---@field annotation_extmark_id number|nil Extmark ID for annotation display (internal)

---@class PersistenceModule
---@field set_data_dir fun(dir: string|nil)
---@field ensure_data_dir fun(): string|nil, string|nil
---@field get_git_info fun(): {root: string|nil, branch: string|nil}
---@field get_storage_path fun(): string|nil, string|nil
---@field save_bookmarks fun(bookmarks: Bookmark[], filepath?: string): boolean
---@field load_bookmarks fun(filepath?: string): Bookmark[]|nil
---@field create_bookmark fun(file: string, line: number, note?: string): Bookmark|nil, string|nil
---@field is_valid_bookmark fun(bookmark: table): boolean

---@private
---@type PersistenceModule
---@diagnostic disable-next-line: missing-fields
local M = {}

---@private
---@type string|nil
local custom_data_dir = nil

-- Git info cache with TTL
---@type {root: string|nil, branch: string|nil}|nil
local _git_info_cache = nil
---@type number
local _cache_time = 0
---@type number
local CACHE_TTL = 5000

---@type boolean
local _git_warning_shown = false

---@return string|nil
local function get_git_root()
	local result = vim.fn.systemlist("git rev-parse --show-toplevel")
	local exit_code = vim.v.shell_error

	if exit_code == 0 and result[1] then
		return result[1]
	end

	-- exit 127 = git not installed (only warn once)
	if exit_code == 127 and not _git_warning_shown then
		_git_warning_shown = true
		vim.notify(
			"phantom.nvim: git command not found. Bookmarks will be stored per working directory instead of per repository/branch.",
			vim.log.levels.DEBUG
		)
	end

	return nil
end

---@return string|nil
local function get_git_branch()
	local result = vim.fn.systemlist("git branch --show-current")
	local exit_code = vim.v.shell_error

	if exit_code ~= 0 then
		return nil
	end

	local branch = result[1]
	if branch and branch ~= "" then
		return branch
	end

	-- detached head (e.g. tag checkout) falls back to short commit hash
	local hash_result = vim.fn.systemlist("git rev-parse --short HEAD")
	if vim.v.shell_error == 0 and hash_result[1] and hash_result[1] ~= "" then
		return hash_result[1]
	end

	return nil
end

---@param dir string|nil
function M.set_data_dir(dir)
	if dir == nil then
		custom_data_dir = nil
		return
	end

	local expanded = vim.fn.expand(dir)

	if expanded:sub(-1) ~= "/" then
		expanded = expanded .. "/"
	end

	custom_data_dir = expanded
end

---@return string
function M.ensure_data_dir()
	local config = require("phantom.config")
	local data_dir = custom_data_dir or config.DEFAULT_DATA_DIR
	vim.fn.mkdir(data_dir, "p")
	return data_dir
end

-- 5s cache to avoid repeated shell calls
---@return { root: string|nil, branch: string|nil }
function M.get_git_info()
	local now = vim.uv.hrtime() / 1e6

	if _git_info_cache and (now - _cache_time) < CACHE_TTL then
		return _git_info_cache
	end

	local result = {
		root = get_git_root(),
		branch = get_git_branch(),
	}

	_git_info_cache = result
	_cache_time = now

	return result
end

-- 12-char sha256 hash of "repo|branch" (or just repo if per_branch_bookmarks=false)
---@return string
function M.get_storage_path()
	local config = require("phantom.config").get()
	local data_dir = M.ensure_data_dir()
	local repo_root = get_git_root() or vim.fn.getcwd()

	if not config.per_branch_bookmarks then
		local hash = vim.fn.sha256(repo_root):sub(1, 12)
		return data_dir .. hash .. ".json"
	end

	local branch = get_git_branch() or "__default__"
	local key = repo_root .. "|" .. branch
	local hash = vim.fn.sha256(key):sub(1, 12)

	return data_dir .. hash .. ".json"
end

---@param bookmarks table
---@param filepath? string
---@return boolean
function M.save_bookmarks(bookmarks, filepath)
	if type(bookmarks) ~= "table" then
		vim.notify("phantom.nvim: save_bookmarks: bookmarks must be a table", vim.log.levels.ERROR)
		return false
	end

	local storage_path = filepath or M.get_storage_path()
	if not storage_path then
		vim.notify("phantom.nvim: save_bookmarks: could not determine storage path", vim.log.levels.ERROR)
		return false
	end

	M.ensure_data_dir()

	-- strip runtime-only fields before persisting
	local clean_bookmarks = {}
	for _, bm in ipairs(bookmarks) do
		table.insert(clean_bookmarks, {
			file = bm.file,
			line = bm.line,
			note = bm.note,
			id = bm.id,
			group = bm.group,
			tags = bm.tags,
		})
	end

	local data = {
		version = 2,
		bookmarks = clean_bookmarks,
	}

	local ok, json_str = pcall(vim.json.encode, data)
	if not ok then
		vim.notify("phantom.nvim: save_bookmarks: JSON encoding failed: " .. tostring(json_str), vim.log.levels.ERROR)
		return false
	end

	local write_ok = pcall(vim.fn.writefile, { json_str }, storage_path)
	if not write_ok then
		vim.notify("phantom.nvim: save_bookmarks: failed to write file: " .. storage_path, vim.log.levels.ERROR)
		return false
	end

	return true
end

---@param filepath? string
---@return table
function M.load_bookmarks(filepath)
	local storage_path = filepath or M.get_storage_path()
	if not storage_path then
		vim.notify("phantom.nvim: load_bookmarks: could not determine storage path", vim.log.levels.WARN)
		return {}
	end

	if vim.fn.filereadable(storage_path) == 0 then
		return {}
	end

	local ok, lines = pcall(vim.fn.readfile, storage_path)
	if not ok then
		vim.notify("phantom.nvim: load_bookmarks: failed to read file: " .. storage_path, vim.log.levels.ERROR)
		return {}
	end

	local json_str = table.concat(lines, "\n")

	local decode_ok, data = pcall(vim.json.decode, json_str)
	if not decode_ok then
		vim.notify("phantom.nvim: load_bookmarks: JSON decoding failed: " .. tostring(data), vim.log.levels.ERROR)
		return {}
	end

	if type(data) ~= "table" then
		vim.notify("phantom.nvim: load_bookmarks: invalid data structure (not a table)", vim.log.levels.ERROR)
		return {}
	end

	if not data.version then
		vim.notify("phantom.nvim: load_bookmarks: missing version field", vim.log.levels.WARN)
		return {}
	end

	if data.version ~= 1 and data.version ~= 2 then
		vim.notify("phantom.nvim: load_bookmarks: unsupported version: " .. tostring(data.version), vim.log.levels.ERROR)
		return {}
	end

	if type(data.bookmarks) ~= "table" then
		vim.notify("phantom.nvim: load_bookmarks: invalid bookmarks field (not a table)", vim.log.levels.ERROR)
		return {}
	end

	return data.bookmarks
end

---@param file string
---@param line number
---@return string
local function generate_bookmark_id(file, line)
	local timestamp = tostring(vim.uv.hrtime())
	local id_key = file .. tostring(line) .. timestamp
	return vim.fn.sha256(id_key):sub(1, 16)
end

---@class CreateBookmarkOpts
---@field note? string Optional annotation text
---@field group? string Optional group name
---@field tags? string[] Optional tags

-- does not save to disk
---@param file string
---@param line number
---@param note_or_opts? string|CreateBookmarkOpts
---@return Bookmark|nil
---@return string|nil error_msg
function M.create_bookmark(file, line, note_or_opts)
	-- Validate inputs
	if type(file) ~= "string" or file == "" then
		vim.notify("phantom.nvim: create_bookmark: file must be a non-empty string", vim.log.levels.ERROR)
		return nil, "file must be a non-empty string"
	end

	if type(line) ~= "number" or line < 1 then
		vim.notify("phantom.nvim: create_bookmark: line must be a positive number", vim.log.levels.ERROR)
		return nil, "line must be a positive number"
	end

	-- backward compat: note_or_opts can be string or opts table
	local note, group, tags
	if type(note_or_opts) == "table" then
		note = note_or_opts.note
		group = note_or_opts.group
		tags = note_or_opts.tags
	else
		note = note_or_opts
	end

	if note ~= nil and type(note) ~= "string" then
		vim.notify("phantom.nvim: create_bookmark: note must be nil or a string", vim.log.levels.ERROR)
		return nil, "note must be nil or a string"
	end

	if group ~= nil and type(group) ~= "string" then
		vim.notify("phantom.nvim: create_bookmark: group must be nil or a string", vim.log.levels.ERROR)
		return nil, "group must be nil or a string"
	end

	if tags ~= nil then
		if type(tags) ~= "table" then
			vim.notify("phantom.nvim: create_bookmark: tags must be nil or a table", vim.log.levels.ERROR)
			return nil, "tags must be nil or a table"
		end
		for i, tag in ipairs(tags) do
			if type(tag) ~= "string" then
				vim.notify("phantom.nvim: create_bookmark: tags[" .. i .. "] must be a string", vim.log.levels.ERROR)
				return nil, "tags must be an array of strings"
			end
		end
	end

	return {
		file = file,
		line = line,
		note = note,
		id = generate_bookmark_id(file, line),
		group = group,
		tags = tags,
		extmark_id = nil,
	}
end

---@param bookmark any
---@return boolean
function M.is_valid_bookmark(bookmark)
	if type(bookmark) ~= "table" then
		return false
	end

	if type(bookmark.file) ~= "string" or bookmark.file == "" then
		return false
	end

	if type(bookmark.line) ~= "number" or bookmark.line < 1 then
		return false
	end

	if type(bookmark.id) ~= "string" or bookmark.id == "" then
		return false
	end

	if bookmark.note ~= nil and type(bookmark.note) ~= "string" then
		return false
	end

	if bookmark.extmark_id ~= nil and type(bookmark.extmark_id) ~= "number" then
		return false
	end

	if bookmark.group ~= nil and type(bookmark.group) ~= "string" then
		return false
	end

	if bookmark.tags ~= nil then
		if type(bookmark.tags) ~= "table" then
			return false
		end
		for _, tag in ipairs(bookmark.tags) do
			if type(tag) ~= "string" then
				return false
			end
		end
	end

	return true
end

return M
