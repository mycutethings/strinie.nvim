---@module 'luassert'
---@diagnostic disable: need-check-nil, param-type-mismatch

local helpers = require("tests.helpers")

describe("phantom.api exception safety", function()
	local api
	local store

	before_each(function()
		helpers.reset_modules()
		api = require("phantom.api")
		store = require("phantom.store")
		local config = require("phantom.config")
		config.setup()
		api._reset_for_testing()
	end)

	describe("wrap_safe", function()
		it("returns false when store throws an error", function()
			local bufnr, test_file = helpers.create_test_buffer()
			vim.api.nvim_win_set_cursor(0, { 1, 0 })

			-- inject a failing store.get_bookmark_at_line
			local original_fn = store.get_bookmark_at_line
			store.get_bookmark_at_line = function()
				error("simulated store failure")
			end

			-- should catch the error and return false instead of propagating
			local result = api.toggle_annotation()
			assert.is_false(result)

			-- restore
			store.get_bookmark_at_line = original_fn
			helpers.cleanup_buffer(bufnr, test_file)
		end)

		it("returns false when navigation throws an error", function()
			local bufnr, test_file = helpers.create_test_buffer()

			-- inject a failing navigation module
			local navigation = require("phantom.navigation")
			local original_next = navigation.next
			navigation.next = function()
				error("simulated navigation failure")
			end

			local result = api.next()
			assert.is_false(result)

			navigation.next = original_next
			helpers.cleanup_buffer(bufnr, test_file)
		end)

		it("returns correct value on success", function()
			local bufnr, test_file = helpers.create_test_buffer()
			vim.api.nvim_win_set_cursor(0, { 1, 0 })

			-- annotate should work normally and return true
			local result = api.annotate("test annotation")
			assert.is_true(result)

			helpers.cleanup_buffer(bufnr, test_file)
		end)

		it("catches errors in delete function", function()
			local bufnr, test_file = helpers.create_test_buffer()
			vim.api.nvim_win_set_cursor(0, { 1, 0 })

			local original_fn = store.get_bookmark_at_line
			store.get_bookmark_at_line = function()
				error("simulated delete failure")
			end

			local result = api.delete()
			assert.is_false(result)

			store.get_bookmark_at_line = original_fn
			helpers.cleanup_buffer(bufnr, test_file)
		end)

		it("catches errors in clear function", function()
			local bufnr, test_file = helpers.create_test_buffer()

			local original_fn = store.get_all_raw
			store.get_all_raw = function()
				error("simulated clear failure")
			end

			local result = api.clear()
			assert.is_false(result)

			store.get_all_raw = original_fn
			helpers.cleanup_buffer(bufnr, test_file)
		end)

		it("catches errors in save function", function()
			local original_fn = store.save
			store.save = function()
				error("simulated save failure")
			end

			local result = api.save()
			assert.is_false(result)

			store.save = original_fn
		end)

		it("catches errors in load function", function()
			local original_fn = store.load
			store.load = function()
				error("simulated load failure")
			end

			local result = api.load()
			assert.is_false(result)

			store.load = original_fn
		end)
	end)
end)
