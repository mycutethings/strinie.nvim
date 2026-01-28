---@toc_entry Hook Registry
---@tag phantom-hooks
---@text
--- # Hook Registry ~
---
--- The hook registry allows external plugins and users to listen to
--- bookmark lifecycle events. Register callbacks to react when bookmarks
--- are created, deleted, updated, or navigated.
---
--- Available events:
--- - `bookmark_created`: fired after a bookmark is successfully created
--- - `bookmark_deleted`: fired after a bookmark is successfully deleted
--- - `bookmark_updated`: fired after a bookmark annotation is updated
--- - `navigation`: fired after jumping to a bookmark via next/prev
---
--- Example:
--- >lua
---   local hooks = require("phantom.hooks")
---
---   hooks.register("bookmark_created", function(ctx)
---     print("Created bookmark:", ctx.bookmark.id)
---   end)
--- <

---@class HooksModule
---@field register fun(event: string, fn: function)
---@field unregister fun(event: string, fn: function): boolean
---@field emit fun(event: string, ctx: table)
---@field _reset_for_testing fun()

---@class BookmarkCreatedContext
---@field bookmark Bookmark
---@field bufnr number
---@field file string
---@field line number

---@class BookmarkDeletedContext
---@field bookmark Bookmark
---@field bufnr number
---@field file string
---@field line number

---@class BookmarkUpdatedContext
---@field bookmark Bookmark
---@field bufnr number
---@field old_note string|nil
---@field new_note string

---@class NavigationContext
---@field bookmark Bookmark
---@field bufnr number
---@field direction "next"|"prev"
---@field from_line number
---@field to_line number

---@type HooksModule
---@diagnostic disable-next-line: missing-fields
local M = {}

---@private
---@type table<string, function[]>
local registry = {}

-- callbacks wrapped in pcall, errors won't break core functionality
---@param event string
---@param fn function
function M.register(event, fn)
	if type(fn) ~= "function" then
		vim.notify("phantom.hooks: register requires a function", vim.log.levels.ERROR)
		return
	end
	registry[event] = registry[event] or {}
	table.insert(registry[event], fn)
end

---@param event string
---@param fn function
---@return boolean
function M.unregister(event, fn)
	if not registry[event] then
		return false
	end
	for i, callback in ipairs(registry[event]) do
		if callback == fn then
			table.remove(registry[event], i)
			return true
		end
	end
	return false
end

---@param event string
---@param ctx table
function M.emit(event, ctx)
	if not registry[event] then
		return
	end
	for _, fn in ipairs(registry[event]) do
		local ok, err = pcall(fn, ctx)
		if not ok then
			vim.notify("phantom hook error [" .. event .. "]: " .. tostring(err), vim.log.levels.WARN)
		end
	end
end

---@private
function M._reset_for_testing()
	registry = {}
end

return M
