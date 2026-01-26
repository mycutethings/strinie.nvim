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

--- Register a callback for a bookmark lifecycle event.
---
--- Callbacks receive a context table with event-specific data.
--- Callbacks are wrapped in pcall - errors won't break core functionality.
---
---@param event string Event name: "bookmark_created", "bookmark_deleted", "bookmark_updated", "navigation"
---@param fn function Callback function receiving context table
---
---@usage >lua
---   local hooks = require("phantom.hooks")
---   hooks.register("bookmark_created", function(ctx)
---     print("Bookmark at " .. ctx.file .. ":" .. ctx.line)
---   end)
--- <
function M.register(event, fn)
	if type(fn) ~= "function" then
		vim.notify("phantom.hooks: register requires a function", vim.log.levels.ERROR)
		return
	end
	registry[event] = registry[event] or {}
	table.insert(registry[event], fn)
end

--- Unregister a previously registered callback.
---
---@param event string Event name
---@param fn function The exact function reference that was registered
---@return boolean success True if the callback was found and removed
---
---@usage >lua
---   local my_callback = function(ctx) ... end
---   hooks.register("bookmark_created", my_callback)
---   hooks.unregister("bookmark_created", my_callback)
--- <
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

--- Emit an event to all registered callbacks.
---
--- This is called internally by phantom.nvim at lifecycle points.
--- User callbacks are wrapped in pcall to prevent errors from
--- breaking core functionality.
---
---@param event string Event name
---@param ctx table Context data passed to callbacks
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

--- Reset hook registry for testing purposes only
---@private
function M._reset_for_testing()
	registry = {}
end

return M
