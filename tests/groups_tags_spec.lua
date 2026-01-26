---@module 'luassert'
---@diagnostic disable: need-check-nil, param-type-mismatch

local helpers = require("tests.helpers")

describe("phantom groups and tags", function()
	describe("persistence schema", function()
		local persistence

		before_each(function()
			helpers.reset_modules()
			persistence = require("phantom.persistence")
			local config = require("phantom.config")
			config.setup()
		end)

		describe("create_bookmark with group/tags", function()
			it("creates bookmark with group", function()
				local bookmark = persistence.create_bookmark("/test/file.lua", 10, {
					note = "test note",
					group = "bugs",
				})

				assert.is_not_nil(bookmark)
				assert.are.equal("/test/file.lua", bookmark.file)
				assert.are.equal(10, bookmark.line)
				assert.are.equal("test note", bookmark.note)
				assert.are.equal("bugs", bookmark.group)
				assert.is_nil(bookmark.tags)
			end)

			it("creates bookmark with tags", function()
				local bookmark = persistence.create_bookmark("/test/file.lua", 10, {
					note = "test note",
					tags = { "urgent", "api" },
				})

				assert.is_not_nil(bookmark)
				assert.are.equal("test note", bookmark.note)
				assert.is_nil(bookmark.group)
				assert.are.same({ "urgent", "api" }, bookmark.tags)
			end)

			it("creates bookmark with both group and tags", function()
				local bookmark = persistence.create_bookmark("/test/file.lua", 10, {
					note = "test note",
					group = "working",
					tags = { "frontend", "css" },
				})

				assert.is_not_nil(bookmark)
				assert.are.equal("working", bookmark.group)
				assert.are.same({ "frontend", "css" }, bookmark.tags)
			end)

			it("maintains backward compatibility with string note", function()
				local bookmark = persistence.create_bookmark("/test/file.lua", 10, "simple note")

				assert.is_not_nil(bookmark)
				assert.are.equal("simple note", bookmark.note)
				assert.is_nil(bookmark.group)
				assert.is_nil(bookmark.tags)
			end)

			it("validates group must be string", function()
				local bookmark, err = persistence.create_bookmark("/test/file.lua", 10, {
					group = 123,
				})

				assert.is_nil(bookmark)
				assert.is_not_nil(err)
			end)

			it("validates tags must be array of strings", function()
				local bookmark, err = persistence.create_bookmark("/test/file.lua", 10, {
					tags = { "valid", 123 },
				})

				assert.is_nil(bookmark)
				assert.is_not_nil(err)
			end)
		end)

		describe("is_valid_bookmark with group/tags", function()
			it("validates bookmark with group", function()
				local bookmark = {
					file = "/test/file.lua",
					line = 10,
					id = "abc123",
					group = "bugs",
				}

				assert.is_true(persistence.is_valid_bookmark(bookmark))
			end)

			it("validates bookmark with tags", function()
				local bookmark = {
					file = "/test/file.lua",
					line = 10,
					id = "abc123",
					tags = { "urgent", "api" },
				}

				assert.is_true(persistence.is_valid_bookmark(bookmark))
			end)

			it("rejects bookmark with invalid group type", function()
				local bookmark = {
					file = "/test/file.lua",
					line = 10,
					id = "abc123",
					group = 123,
				}

				assert.is_false(persistence.is_valid_bookmark(bookmark))
			end)

			it("rejects bookmark with invalid tags type", function()
				local bookmark = {
					file = "/test/file.lua",
					line = 10,
					id = "abc123",
					tags = "not-an-array",
				}

				assert.is_false(persistence.is_valid_bookmark(bookmark))
			end)

			it("rejects bookmark with non-string tag", function()
				local bookmark = {
					file = "/test/file.lua",
					line = 10,
					id = "abc123",
					tags = { "valid", 123 },
				}

				assert.is_false(persistence.is_valid_bookmark(bookmark))
			end)
		end)

		describe("save/load with group/tags", function()
			local temp_file

			before_each(function()
				temp_file = vim.fn.tempname() .. ".json"
			end)

			after_each(function()
				vim.fn.delete(temp_file)
			end)

			it("saves and loads bookmarks with group/tags", function()
				local bookmarks = {
					{
						file = "/test/file1.lua",
						line = 10,
						id = "id1",
						note = "note 1",
						group = "bugs",
						tags = { "urgent" },
					},
					{
						file = "/test/file2.lua",
						line = 20,
						id = "id2",
						note = "note 2",
						group = "features",
						tags = { "frontend", "api" },
					},
				}

				local save_ok = persistence.save_bookmarks(bookmarks, temp_file)
				assert.is_true(save_ok)

				local loaded = persistence.load_bookmarks(temp_file)
				assert.are.equal(2, #loaded)
				assert.are.equal("bugs", loaded[1].group)
				assert.are.same({ "urgent" }, loaded[1].tags)
				assert.are.equal("features", loaded[2].group)
				assert.are.same({ "frontend", "api" }, loaded[2].tags)
			end)

			it("saves with version 2", function()
				local bookmarks = {
					{
						file = "/test/file.lua",
						line = 10,
						id = "id1",
						group = "test",
					},
				}

				persistence.save_bookmarks(bookmarks, temp_file)

				local content = table.concat(vim.fn.readfile(temp_file), "\n")
				local data = vim.json.decode(content)
				assert.are.equal(2, data.version)
			end)
		end)

		describe("version migration", function()
			local temp_file

			before_each(function()
				temp_file = vim.fn.tempname() .. ".json"
			end)

			after_each(function()
				vim.fn.delete(temp_file)
			end)

			it("loads v1 bookmarks without group/tags", function()
				-- Create v1 format file
				local v1_data = {
					version = 1,
					bookmarks = {
						{
							file = "/test/file.lua",
							line = 10,
							id = "id1",
							note = "old bookmark",
						},
					},
				}
				vim.fn.writefile({ vim.json.encode(v1_data) }, temp_file)

				local loaded = persistence.load_bookmarks(temp_file)
				assert.are.equal(1, #loaded)
				assert.are.equal("/test/file.lua", loaded[1].file)
				assert.are.equal("old bookmark", loaded[1].note)
				-- v1 bookmarks should have nil group/tags (not missing keys)
				assert.is_nil(loaded[1].group)
				assert.is_nil(loaded[1].tags)
			end)

			it("loads v2 bookmarks with group/tags", function()
				local v2_data = {
					version = 2,
					bookmarks = {
						{
							file = "/test/file.lua",
							line = 10,
							id = "id1",
							note = "new bookmark",
							group = "bugs",
							tags = { "urgent" },
						},
					},
				}
				vim.fn.writefile({ vim.json.encode(v2_data) }, temp_file)

				local loaded = persistence.load_bookmarks(temp_file)
				assert.are.equal(1, #loaded)
				assert.are.equal("bugs", loaded[1].group)
				assert.are.same({ "urgent" }, loaded[1].tags)
			end)

			it("rejects unsupported version", function()
				local v99_data = {
					version = 99,
					bookmarks = {},
				}
				vim.fn.writefile({ vim.json.encode(v99_data) }, temp_file)

				local loaded = persistence.load_bookmarks(temp_file)
				assert.are.equal(0, #loaded)
			end)
		end)
	end)

	describe("store indexing", function()
		local store, persistence

		before_each(function()
			helpers.reset_modules()
			store = require("phantom.store")
			persistence = require("phantom.persistence")
			local config = require("phantom.config")
			config.setup()
			store._reset_for_testing()
		end)

		describe("group indexing", function()
			it("indexes bookmarks by group on add", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10, { group = "bugs" })
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { group = "bugs" })
				local bm3 = persistence.create_bookmark("/test/file3.lua", 30, { group = "features" })

				store.add_bookmark(bm1)
				store.add_bookmark(bm2)
				store.add_bookmark(bm3)

				local bugs = store.get_bookmarks_by_group("bugs")
				assert.are.equal(2, #bugs)

				local features = store.get_bookmarks_by_group("features")
				assert.are.equal(1, #features)
			end)

			it("indexes bookmarks without group as default", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10)
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { group = "bugs" })

				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				local default_group = store.get_bookmarks_by_group(nil)
				assert.are.equal(1, #default_group)
				assert.are.equal("/test/file1.lua", default_group[1].file)
			end)

			it("removes from group index on remove", function()
				local bm = persistence.create_bookmark("/test/file.lua", 10, { group = "bugs" })
				store.add_bookmark(bm)

				assert.are.equal(1, #store.get_bookmarks_by_group("bugs"))

				store.remove_bookmark(bm)
				assert.are.equal(0, #store.get_bookmarks_by_group("bugs"))
			end)

			it("returns all groups in use", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10, { group = "bugs" })
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { group = "features" })
				local bm3 = persistence.create_bookmark("/test/file3.lua", 30, { group = "alpha" })

				store.add_bookmark(bm1)
				store.add_bookmark(bm2)
				store.add_bookmark(bm3)

				local groups = store.get_all_groups()
				assert.are.same({ "alpha", "bugs", "features" }, groups)
			end)

			it("excludes default group from get_all_groups", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10)
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { group = "bugs" })

				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				local groups = store.get_all_groups()
				assert.are.same({ "bugs" }, groups)
			end)
		end)

		describe("tag indexing", function()
			it("indexes bookmarks by tag on add", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10, { tags = { "urgent", "api" } })
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { tags = { "urgent" } })

				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				local urgent = store.get_bookmarks_by_tag("urgent")
				assert.are.equal(2, #urgent)

				local api = store.get_bookmarks_by_tag("api")
				assert.are.equal(1, #api)
			end)

			it("returns empty for non-existent tag", function()
				local bm = persistence.create_bookmark("/test/file.lua", 10, { tags = { "urgent" } })
				store.add_bookmark(bm)

				local result = store.get_bookmarks_by_tag("nonexistent")
				assert.are.equal(0, #result)
			end)

			it("removes from tag index on remove", function()
				local bm = persistence.create_bookmark("/test/file.lua", 10, { tags = { "urgent" } })
				store.add_bookmark(bm)

				assert.are.equal(1, #store.get_bookmarks_by_tag("urgent"))

				store.remove_bookmark(bm)
				assert.are.equal(0, #store.get_bookmarks_by_tag("urgent"))
			end)

			it("returns all tags in use", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10, { tags = { "urgent", "api" } })
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { tags = { "frontend" } })

				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				local tags = store.get_all_tags()
				assert.are.same({ "api", "frontend", "urgent" }, tags)
			end)

			it("handles bookmarks without tags", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10)
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { tags = { "urgent" } })

				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				local tags = store.get_all_tags()
				assert.are.same({ "urgent" }, tags)
			end)
		end)

		describe("clear operations", function()
			it("clears group and tag indexes on clear_all", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10, { group = "bugs", tags = { "urgent" } })
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { group = "features", tags = { "api" } })

				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				store.clear_all_bookmarks()

				assert.are.equal(0, #store.get_all_groups())
				assert.are.equal(0, #store.get_all_tags())
				assert.are.equal(0, #store.get_bookmarks_by_group("bugs"))
				assert.are.equal(0, #store.get_bookmarks_by_tag("urgent"))
			end)
		end)
	end)

	describe("api functions", function()
		local api, store, persistence

		before_each(function()
			helpers.reset_modules()
			api = require("phantom.api")
			store = require("phantom.store")
			persistence = require("phantom.persistence")
			local config = require("phantom.config")
			config.setup()
			store._reset_for_testing()
		end)

		describe("get_groups", function()
			it("returns empty array when no groups", function()
				local groups = api.get_groups()
				assert.are.same({}, groups)
			end)

			it("returns all groups in use", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10, { group = "bugs" })
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { group = "features" })
				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				local groups = api.get_groups()
				assert.are.same({ "bugs", "features" }, groups)
			end)
		end)

		describe("get_tags", function()
			it("returns empty array when no tags", function()
				local tags = api.get_tags()
				assert.are.same({}, tags)
			end)

			it("returns all tags in use", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10, { tags = { "urgent", "api" } })
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { tags = { "frontend" } })
				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				local tags = api.get_tags()
				assert.are.same({ "api", "frontend", "urgent" }, tags)
			end)
		end)

		describe("get_bookmarks_by_tag", function()
			it("returns bookmarks with specific tag", function()
				local bm1 = persistence.create_bookmark("/test/file1.lua", 10, { tags = { "urgent" } })
				local bm2 = persistence.create_bookmark("/test/file2.lua", 20, { tags = { "urgent", "api" } })
				local bm3 = persistence.create_bookmark("/test/file3.lua", 30, { tags = { "api" } })
				store.add_bookmark(bm1)
				store.add_bookmark(bm2)
				store.add_bookmark(bm3)

				local urgent = api.get_bookmarks_by_tag("urgent")
				assert.are.equal(2, #urgent)

				local api_tag = api.get_bookmarks_by_tag("api")
				assert.are.equal(2, #api_tag)
			end)

			it("returns empty for non-existent tag", function()
				local result = api.get_bookmarks_by_tag("nonexistent")
				assert.are.same({}, result)
			end)
		end)
	end)

	describe("group navigation", function()
		local navigation, store, persistence, hooks

		before_each(function()
			helpers.reset_modules()
			navigation = require("phantom.navigation")
			store = require("phantom.store")
			persistence = require("phantom.persistence")
			hooks = require("phantom.hooks")
			local config = require("phantom.config")
			config.setup()
			store._reset_for_testing()
			hooks._reset_for_testing()
		end)

		describe("next_in_group", function()
			it("returns false when no bookmarks in group", function()
				local result = navigation.next_in_group("nonexistent")
				assert.is_false(result)
			end)

			it("navigates to single bookmark in group", function()
				local bufnr, test_file = helpers.create_test_buffer({ "Line 1", "Line 2", "Line 3" })
				-- normalize path to handle symlink resolution (macOS /var -> /private/var)
				local normalized_file = vim.fn.fnamemodify(test_file, ":p")

				local bm = persistence.create_bookmark(normalized_file, 2, { group = "bugs" })
				store.add_bookmark(bm)

				vim.api.nvim_win_set_cursor(0, { 1, 0 })
				local result = navigation.next_in_group("bugs")

				assert.is_true(result)
				local cursor = vim.api.nvim_win_get_cursor(0)
				assert.are.equal(2, cursor[1])

				helpers.cleanup_buffer(bufnr, test_file)
			end)

			it("navigates between bookmarks in same file", function()
				local bufnr, test_file = helpers.create_test_buffer({ "Line 1", "Line 2", "Line 3", "Line 4", "Line 5" })
				local normalized_file = vim.fn.fnamemodify(test_file, ":p")

				local bm1 = persistence.create_bookmark(normalized_file, 1, { group = "bugs" })
				local bm2 = persistence.create_bookmark(normalized_file, 3, { group = "bugs" })
				local bm3 = persistence.create_bookmark(normalized_file, 5, { group = "bugs" })
				store.add_bookmark(bm1)
				store.add_bookmark(bm2)
				store.add_bookmark(bm3)

				vim.api.nvim_win_set_cursor(0, { 1, 0 })
				navigation.next_in_group("bugs")
				assert.are.equal(3, vim.api.nvim_win_get_cursor(0)[1])

				navigation.next_in_group("bugs")
				assert.are.equal(5, vim.api.nvim_win_get_cursor(0)[1])

				-- wraps to first
				navigation.next_in_group("bugs")
				assert.are.equal(1, vim.api.nvim_win_get_cursor(0)[1])

				helpers.cleanup_buffer(bufnr, test_file)
			end)

			it("emits navigation event with group context", function()
				local bufnr, test_file = helpers.create_test_buffer({ "Line 1", "Line 2", "Line 3" })
				local normalized_file = vim.fn.fnamemodify(test_file, ":p")

				local bm = persistence.create_bookmark(normalized_file, 2, { group = "bugs" })
				store.add_bookmark(bm)

				local received_ctx = nil
				hooks.register("navigation", function(ctx)
					received_ctx = ctx
				end)

				vim.api.nvim_win_set_cursor(0, { 1, 0 })
				navigation.next_in_group("bugs")

				assert.is_not_nil(received_ctx)
				assert.are.equal("next", received_ctx.direction)
				assert.are.equal("bugs", received_ctx.group)
				assert.are.equal(1, received_ctx.from_line)
				assert.are.equal(2, received_ctx.to_line)

				helpers.cleanup_buffer(bufnr, test_file)
			end)
		end)

		describe("prev_in_group", function()
			it("navigates backward between bookmarks", function()
				local bufnr, test_file = helpers.create_test_buffer({ "Line 1", "Line 2", "Line 3", "Line 4", "Line 5" })
				local normalized_file = vim.fn.fnamemodify(test_file, ":p")

				local bm1 = persistence.create_bookmark(normalized_file, 1, { group = "bugs" })
				local bm2 = persistence.create_bookmark(normalized_file, 3, { group = "bugs" })
				local bm3 = persistence.create_bookmark(normalized_file, 5, { group = "bugs" })
				store.add_bookmark(bm1)
				store.add_bookmark(bm2)
				store.add_bookmark(bm3)

				vim.api.nvim_win_set_cursor(0, { 5, 0 })
				navigation.prev_in_group("bugs")
				assert.are.equal(3, vim.api.nvim_win_get_cursor(0)[1])

				navigation.prev_in_group("bugs")
				assert.are.equal(1, vim.api.nvim_win_get_cursor(0)[1])

				-- wraps to last
				navigation.prev_in_group("bugs")
				assert.are.equal(5, vim.api.nvim_win_get_cursor(0)[1])

				helpers.cleanup_buffer(bufnr, test_file)
			end)
		end)

		describe("default group navigation", function()
			it("navigates bookmarks without group", function()
				local bufnr, test_file = helpers.create_test_buffer({ "Line 1", "Line 2", "Line 3" })
				local normalized_file = vim.fn.fnamemodify(test_file, ":p")

				local bm1 = persistence.create_bookmark(normalized_file, 1)
				local bm2 = persistence.create_bookmark(normalized_file, 3)
				store.add_bookmark(bm1)
				store.add_bookmark(bm2)

				vim.api.nvim_win_set_cursor(0, { 1, 0 })
				navigation.next_in_group(nil)
				assert.are.equal(3, vim.api.nvim_win_get_cursor(0)[1])

				helpers.cleanup_buffer(bufnr, test_file)
			end)
		end)
	end)

	describe("picker utils", function()
		local picker_utils, persistence

		before_each(function()
			helpers.reset_modules()
			picker_utils = require("phantom.picker.utils")
			persistence = require("phantom.persistence")
			local config = require("phantom.config")
			config.setup()
		end)

		describe("build_picker_items", function()
			it("includes group in text", function()
				local bookmarks = {
					persistence.create_bookmark("/test/file.lua", 10, { group = "bugs", note = "fix this" }),
				}

				local items = picker_utils.build_picker_items(bookmarks)
				assert.are.equal(1, #items)
				assert.is_truthy(items[1].text:match("%[bugs%]"))
				assert.are.equal("bugs", items[1].group)
			end)

			it("includes tags in text", function()
				local bookmarks = {
					persistence.create_bookmark("/test/file.lua", 10, { tags = { "urgent", "api" } }),
				}

				local items = picker_utils.build_picker_items(bookmarks)
				assert.are.equal(1, #items)
				assert.is_truthy(items[1].text:match("#urgent"))
				assert.is_truthy(items[1].text:match("#api"))
				assert.are.same({ "urgent", "api" }, items[1].tags)
			end)

			it("formats note with separator", function()
				local bookmarks = {
					persistence.create_bookmark("/test/file.lua", 10, { note = "test note" }),
				}

				local items = picker_utils.build_picker_items(bookmarks)
				assert.is_truthy(items[1].text:match("| test note"))
			end)
		end)

		describe("filter_bookmarks", function()
			it("filters by group", function()
				local bookmarks = {
					persistence.create_bookmark("/test/file1.lua", 10, { group = "bugs" }),
					persistence.create_bookmark("/test/file2.lua", 20, { group = "features" }),
					persistence.create_bookmark("/test/file3.lua", 30, { group = "bugs" }),
				}

				local filtered = picker_utils.filter_bookmarks(bookmarks, { group = "bugs" })
				assert.are.equal(2, #filtered)
				assert.are.equal("bugs", filtered[1].group)
				assert.are.equal("bugs", filtered[2].group)
			end)

			it("filters by tag", function()
				local bookmarks = {
					persistence.create_bookmark("/test/file1.lua", 10, { tags = { "urgent", "api" } }),
					persistence.create_bookmark("/test/file2.lua", 20, { tags = { "frontend" } }),
					persistence.create_bookmark("/test/file3.lua", 30, { tags = { "urgent" } }),
				}

				local filtered = picker_utils.filter_bookmarks(bookmarks, { tag = "urgent" })
				assert.are.equal(2, #filtered)
			end)

			it("filters by both group and tag", function()
				local bookmarks = {
					persistence.create_bookmark("/test/file1.lua", 10, { group = "bugs", tags = { "urgent" } }),
					persistence.create_bookmark("/test/file2.lua", 20, { group = "bugs", tags = { "low" } }),
					persistence.create_bookmark("/test/file3.lua", 30, { group = "features", tags = { "urgent" } }),
				}

				local filtered = picker_utils.filter_bookmarks(bookmarks, { group = "bugs", tag = "urgent" })
				assert.are.equal(1, #filtered)
				assert.are.equal("/test/file1.lua", filtered[1].file)
			end)

			it("returns all bookmarks with nil filter", function()
				local bookmarks = {
					persistence.create_bookmark("/test/file1.lua", 10, { group = "bugs" }),
					persistence.create_bookmark("/test/file2.lua", 20),
				}

				local filtered = picker_utils.filter_bookmarks(bookmarks, nil)
				assert.are.equal(2, #filtered)
			end)

			it("returns empty when no matches", function()
				local bookmarks = {
					persistence.create_bookmark("/test/file1.lua", 10, { group = "bugs" }),
				}

				local filtered = picker_utils.filter_bookmarks(bookmarks, { group = "features" })
				assert.are.equal(0, #filtered)
			end)
		end)
	end)
end)
