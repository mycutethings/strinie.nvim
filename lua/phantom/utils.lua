---@class UtilsModule
---@field normalize_filepath fun(path: string): string
---@field validate_buffer_for_bookmarks fun(bufnr: number): boolean, string|nil
---@field ensure_buffer_for_file fun(filepath: string): number|nil, string|nil
---@field toggle_quickfix fun(): nil

---@type UtilsModule
---@diagnostic disable-next-line: missing-fields
local M = {}

---@param path string
---@return string
function M.normalize_filepath(path)
	if path == "" then
		return ""
	end
	return vim.fn.resolve(vim.fn.fnamemodify(path, ":p"))
end

---@param bufnr number
---@return boolean
---@return string|nil error_msg
function M.validate_buffer_for_bookmarks(bufnr)
	-- Check if buffer exists and is valid
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return false, "Invalid buffer"
	end

	-- Get buffer filepath
	local filepath = vim.api.nvim_buf_get_name(bufnr)

	-- Check if buffer has a name
	if filepath == "" then
		return false, "Cannot bookmark unnamed buffer"
	end

	-- Check buffer type (only normal files can have bookmarks)
	local buftype = vim.bo[bufnr].buftype
	if buftype ~= "" then
		return false, "Cannot bookmark special buffers (terminal, help, etc.)"
	end

	-- Check if buffer is modifiable
	if not vim.bo[bufnr].modifiable then
		return false, "Cannot bookmark read-only buffer"
	end

	-- Check for special buffer schemes (term://, fugitive://, etc.)
	if filepath:match("^%w+://") then
		return false, "Cannot bookmark special buffers (protocol schemes)"
	end

	return true, nil
end

---@param filepath string
---@return number|nil
---@return string|nil error_msg
function M.ensure_buffer_for_file(filepath)
	local bufnr = vim.fn.bufnr(filepath)
	if bufnr == -1 then
		bufnr = vim.fn.bufadd(filepath)
	end

	if not vim.api.nvim_buf_is_valid(bufnr) then
		return nil, "Failed to create buffer for file: " .. filepath
	end

	vim.fn.bufload(bufnr)

	if not vim.api.nvim_buf_is_loaded(bufnr) then
		return nil, "Failed to load buffer for file: " .. filepath
	end

	return bufnr, nil
end

function M.toggle_quickfix()
	for _, w in ipairs(vim.fn.getwininfo()) do
		if w.quickfix == 1 then
			vim.cmd("cclose")
			return
		end
	end
	vim.cmd("copen")
end

return M
