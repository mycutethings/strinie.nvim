---@class DisplayModule
---@field get_namespace fun(): number
---@field setup_signs fun(opts: table)
---@field get_config fun(): table
---@field is_initialized fun(): boolean
---@field show_annotation fun(bufnr: number, line: number, note: string): number|nil
---@field hide_annotation fun(bufnr: number, extmark_id: number): boolean
---@field set_bookmark_mark fun(bufnr: number, bookmark: Bookmark): number|nil
---@field get_extmark_line fun(bufnr: number, extmark_id: number): number|nil
---@field delete_bookmark_mark fun(bufnr: number, extmark_id: number)
---@field clear_buffer_marks fun(bufnr: number)
---@field clear_buffer_signs fun(bufnr: number): boolean
---@field place_sign fun(bufnr: number, line: number, sign_id: number)
---@field unplace_sign fun(bufnr: number, sign_id: number)

---@type DisplayModule
---@diagnostic disable-next-line: missing-fields
local M = {}

---@type number|nil
local _namespace = nil

---@type boolean
local _highlights_defined = false

---@param bufnr any
---@return boolean
local function is_valid_buffer(bufnr)
	return type(bufnr) == "number" and vim.api.nvim_buf_is_valid(bufnr)
end

local function ensure_highlights_defined()
	if _highlights_defined then
		return
	end
	_highlights_defined = true

	local existing = vim.api.nvim_get_hl(0, { name = "PhantomAnnotation" })
	if vim.tbl_isempty(existing) then
		vim.api.nvim_set_hl(0, "PhantomAnnotation", { link = "DiagnosticVirtualTextHint" })
	end
end

---@return number
function M.get_namespace()
	if not _namespace then
		_namespace = vim.api.nvim_create_namespace("phantom")
	end
	return _namespace
end

local config = require("phantom.config")

---@type boolean
local _signs_defined = false

local function ensure_signs_defined()
	if _signs_defined then
		return
	end
	_signs_defined = true

	local cfg = config.get()
	vim.fn.sign_define("PhantomBookmark", {
		text = cfg.sign,
		texthl = cfg.sign_hl,
		linehl = cfg.line_hl or "",
	})
end

---@param opts? PhantomConfig
function M.setup_signs(opts)
	-- Config is already set up by init.lua, this is just for compatibility
	-- The config module handles merging with defaults
	if opts and not config.is_setup() then
		config.setup(opts)
	end
	-- Don't call sign_define here - it will be called lazily when first needed
end

---@return PhantomConfig
function M.get_config()
	return config.get()
end

---@return boolean
function M.is_initialized()
	return config.is_setup()
end

---@param bufnr number
---@param line number
---@param note string
---@return number|nil
function M.show_annotation(bufnr, line, note)
	ensure_highlights_defined()

	if not is_valid_buffer(bufnr) then
		vim.notify("phantom.nvim: show_annotation: invalid buffer", vim.log.levels.WARN)
		return nil
	end

	local line_count = vim.api.nvim_buf_line_count(bufnr)
	if line < 1 or line > line_count then
		vim.notify(
			string.format("phantom.nvim: Cannot show annotation at line %d (buffer has %d lines)", line, line_count),
			vim.log.levels.WARN
		)
		return nil
	end

	local cfg = config.get()
	local hl_group = cfg.virt_text_hl or "PhantomAnnotation"
	local prefix = cfg.annotation_prefix or "  "
	local virt_text_pos = cfg.virt_text_pos or "eol"

	-- nvim_buf_set_extmark uses 0-based line numbers
	local extmark_id = vim.api.nvim_buf_set_extmark(bufnr, M.get_namespace(), line - 1, 0, {
		virt_text = { { prefix .. note, hl_group } },
		virt_text_pos = virt_text_pos,
	})

	return extmark_id
end

---@param bufnr number
---@param extmark_id number
---@return boolean
function M.hide_annotation(bufnr, extmark_id)
	if not is_valid_buffer(bufnr) then
		return false
	end

	-- Try to delete extmark (may fail if extmark doesn't exist, which is OK)
	local ok = pcall(vim.api.nvim_buf_del_extmark, bufnr, M.get_namespace(), extmark_id)
	return ok
end

-- extmark for line tracking - moves with edits, separate from annotation extmark
---@param bufnr number
---@param bookmark Bookmark
---@return number|nil
function M.set_bookmark_mark(bufnr, bookmark)
	-- Validate inputs
	if not is_valid_buffer(bufnr) then
		vim.notify("phantom.nvim: set_bookmark_mark: invalid buffer number", vim.log.levels.ERROR)
		return nil
	end

	if type(bookmark) ~= "table" or type(bookmark.line) ~= "number" then
		vim.notify("phantom.nvim: set_bookmark_mark: invalid bookmark structure", vim.log.levels.ERROR)
		return nil
	end

	local line = bookmark.line - 1
	local line_count = vim.api.nvim_buf_line_count(bufnr)
	if line < 0 or line >= line_count then
		vim.notify(
			string.format(
				"phantom.nvim: set_bookmark_mark: line %d out of bounds (buffer has %d lines)",
				bookmark.line,
				line_count
			),
			vim.log.levels.ERROR
		)
		return nil
	end

	-- right_gravity=false keeps mark at line start when text inserted there
	local ok, extmark_id = pcall(vim.api.nvim_buf_set_extmark, bufnr, M.get_namespace(), line, 0, {
		right_gravity = false,
	})

	if not ok then
		vim.notify(
			string.format("phantom.nvim: set_bookmark_mark: failed to create extmark: %s", tostring(extmark_id)),
			vim.log.levels.ERROR
		)
		return nil
	end

	return extmark_id
end

-- returns current line - extmark may have moved with edits
---@param bufnr number
---@param extmark_id number
---@return number|nil
function M.get_extmark_line(bufnr, extmark_id)
	-- Validate inputs
	if not is_valid_buffer(bufnr) then
		vim.notify("phantom.nvim: get_extmark_line: invalid buffer number", vim.log.levels.ERROR)
		return nil
	end

	if type(extmark_id) ~= "number" then
		vim.notify("phantom.nvim: get_extmark_line: invalid extmark ID", vim.log.levels.ERROR)
		return nil
	end

	local ok, pos = pcall(vim.api.nvim_buf_get_extmark_by_id, bufnr, M.get_namespace(), extmark_id, {})

	if not ok then
		return nil
	end

	-- nvim returns {row, col} with 0-indexed row
	if type(pos) == "table" and type(pos[1]) == "number" then
		return pos[1] + 1
	end

	return nil
end

---@param bufnr number
---@param extmark_id number
---@return boolean
function M.delete_bookmark_mark(bufnr, extmark_id)
	-- Validate inputs
	if not is_valid_buffer(bufnr) then
		vim.notify("phantom.nvim: delete_bookmark_mark: invalid buffer number", vim.log.levels.ERROR)
		return false
	end

	if type(extmark_id) ~= "number" then
		vim.notify("phantom.nvim: delete_bookmark_mark: invalid extmark ID", vim.log.levels.ERROR)
		return false
	end

	local ok = pcall(vim.api.nvim_buf_del_extmark, bufnr, M.get_namespace(), extmark_id)

	if not ok then
		vim.notify(
			string.format("phantom.nvim: delete_bookmark_mark: failed to delete extmark %d", extmark_id),
			vim.log.levels.WARN
		)
		return false
	end

	return true
end

---@param bufnr number
---@return boolean
function M.clear_buffer_marks(bufnr)
	-- Validate input
	if not is_valid_buffer(bufnr) then
		vim.notify("phantom.nvim: clear_buffer_marks: invalid buffer number", vim.log.levels.ERROR)
		return false
	end

	local ok = pcall(vim.api.nvim_buf_clear_namespace, bufnr, M.get_namespace(), 0, -1)

	if not ok then
		vim.notify("phantom.nvim: clear_buffer_marks: failed to clear extmarks", vim.log.levels.ERROR)
		return false
	end

	return true
end

local SIGN_GROUP = "phantom_signs"

---@param bufnr number
---@param line number
---@param sign_id number
function M.place_sign(bufnr, line, sign_id)
	ensure_signs_defined()
	vim.fn.sign_place(sign_id, SIGN_GROUP, "PhantomBookmark", bufnr, { lnum = line, priority = 10 })
end

---@param bufnr number
---@param sign_id number
function M.unplace_sign(bufnr, sign_id)
	vim.fn.sign_unplace(SIGN_GROUP, {
		buffer = bufnr,
		id = sign_id,
	})
end

---@param bufnr number
---@return boolean
function M.clear_buffer_signs(bufnr)
	if not is_valid_buffer(bufnr) then
		return false
	end

	vim.fn.sign_unplace(SIGN_GROUP, { buffer = bufnr })
	return true
end

return M
