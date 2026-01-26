# phantom.nvim

```
      .,ad88888ba,.
     .,ad8888888888888a,
    d8P"""98888P"""98888b,
    9b    d8888,    `9888B
  ,d88aaa8888888b,,,d888P'
 d8888888888888888888888b
d888888P""98888888888888P
88888P'    9888888888888
`98P'       9888888888P'
             `"9888P"'
                `"'
```

Virtual text annotations for Neovim. Add personal notes to your code without modifying files.

## Features

**Core**
- Virtual text annotations that persist across sessions
- Git branch-scoped bookmarks (optional)
- Project-specific bookmark directories
- Quickfix list integration

**Organization**
- Groups: categorize bookmarks exclusively (e.g., "bugs", "todo", "review")
- Tags: multi-label bookmarks (e.g., #api, #urgent)
- Filter and navigate by group or tag

**Picker Integration**
- Snacks.nvim, Telescope, fzf-lua, or vim.ui.select fallback
- Search, edit, and delete annotations from picker
- Filter by group or tag

**Extensibility**
- Hook registry for custom callbacks on bookmark events
- Sidekick.nvim integration for AI assistants

## Requirements

- Neovim 0.11+
- Optional: [snacks.nvim](https://github.com/folke/snacks.nvim), [telescope.nvim](https://github.com/nvim-telescope/telescope.nvim), or [fzf-lua](https://github.com/ibhagwan/fzf-lua) for picker
- Optional: [sidekick.nvim](https://github.com/folke/sidekick.nvim) for AI integration

## Installation

Using lazy.nvim:

```lua
{
  "bearded-giant/phantom.nvim",
  opts = {},
}
```

## Configuration

Default options:

```lua
{
  sign = "󱙝",
  sign_hl = "DiagnosticInfo",
  virt_text_hl = "PhantomAnnotation",
  annotation_prefix = " 󰆉 ",
  line_hl = nil,
  virt_text_pos = "eol",
  data_dir = nil,
  per_branch_bookmarks = true,
  picker = "auto",
  picker_keys = {
    delete = { key = "d", mode = { "n" } },
    edit_annotation = { key = "a", mode = { "n" } },
  },
}
```

## Keymaps

phantom.nvim provides no default keymaps. Example setup:

```lua
local phantom = require("phantom.api")
local picker = require("phantom.picker")
local prefix = "<leader>h"

vim.keymap.set("n", prefix .. "a", phantom.annotate, { desc = "Annotate" })
vim.keymap.set("n", prefix .. "d", phantom.delete, { desc = "Delete bookmark" })
vim.keymap.set("n", prefix .. "n", phantom.next, { desc = "Next bookmark" })
vim.keymap.set("n", prefix .. "p", phantom.prev, { desc = "Previous bookmark" })
vim.keymap.set("n", prefix .. "l", picker.show, { desc = "Show picker" })
vim.keymap.set("n", prefix .. "t", phantom.toggle_annotation, { desc = "Toggle annotation" })
vim.keymap.set("n", prefix .. "T", phantom.toggle_all_lines, { desc = "Toggle all" })
vim.keymap.set("n", prefix .. "q", phantom.to_quickfix, { desc = "To quickfix" })
vim.keymap.set("n", prefix .. "C", phantom.clear_all, { desc = "Clear all" })
```

## Commands

**Annotations**
- `PhantomAnnotate` - annotate current line
- `PhantomDelete` - delete bookmark at cursor
- `PhantomClear` - clear current buffer bookmarks
- `PhantomClearAll` - clear all bookmarks

**Navigation**
- `PhantomNext` / `PhantomPrev` - jump between bookmarks
- `PhantomNextInGroup [group]` / `PhantomPrevInGroup [group]` - navigate within group

**Groups and Tags**
- `PhantomSetGroup [group]` - set group for bookmark at cursor
- `PhantomAddTag [tag]` - add tag to bookmark
- `PhantomRemoveTag [tag]` - remove tag from bookmark
- `PhantomClearGroup [group]` - delete all bookmarks in group

**Picker**
- `PhantomList` - open picker
- `PhantomPickerGroup [group]` - open picker filtered by group
- `PhantomPickerTag [tag]` - open picker filtered by tag

**Utilities**
- `PhantomQf` / `PhantomQfAll` - send bookmarks to quickfix
- `PhantomChangeDataDir [path]` - switch bookmark directory

## API

```lua
local phantom = require("phantom.api")
local picker = require("phantom.picker")

-- annotations
phantom.annotate()
phantom.delete()
phantom.toggle_annotation()
phantom.toggle_all_lines()
phantom.clear_all()

-- navigation
phantom.next()
phantom.prev()
phantom.next_in_group(group)
phantom.prev_in_group(group)

-- groups
phantom.set_group(group)
phantom.get_groups()
phantom.clear_group(group)

-- tags
phantom.add_tag(tag)
phantom.remove_tag(tag)
phantom.get_tags()
phantom.get_bookmarks_by_tag(tag)

-- picker
picker.show()
picker.show_group(group)
picker.show_tag(tag)

-- utilities
phantom.to_quickfix()
phantom.yank_locations()
phantom.change_data_dir(path)
```

## Integrations

### Picker

Supports snacks.nvim, telescope.nvim, fzf-lua, or vim.ui.select fallback. Auto-detection by default.

Picker actions:
- `<CR>` - jump to bookmark
- `d` - delete bookmark
- `a` - edit annotation

### Sidekick.nvim

```lua
local phantom_sk = require("phantom.sidekick")

{
  "folke/sidekick.nvim",
  opts = {
    cli = {
      prompts = {
        phantom_all = function()
          return phantom_sk.get_locations()
        end,
        phantom_buffer = function()
          return phantom_sk.get_locations({ current_buffer = true })
        end,
      },
    },
  },
}
```

### Project-Specific Bookmarks

```lua
vim.api.nvim_create_autocmd("DirChanged", {
  callback = function()
    require("phantom.api").change_data_dir(vim.fn.getcwd() .. "/.bookmarks/")
  end,
})
```

### Hook Registry

Register callbacks for bookmark events:

```lua
local hooks = require("phantom.hooks")

hooks.register("bookmark:added", function(ctx)
  print("Added bookmark:", ctx.bookmark.file, ctx.bookmark.line)
end)

hooks.register("bookmark:removed", function(ctx)
  print("Removed bookmark:", ctx.bookmark.id)
end)
```

## Acknowledgements

This plugin is based on the original work by [TheNoeTrevino](https://github.com/TheNoeTrevino/phantom.nvim).

## Similar Plugins

- [harpoon.nvim](https://github.com/ThePrimeagen/harpoon)
- [spelunk.nvim](https://github.com/EvWilson/spelunk.nvim)
- [marks.nvim](https://github.com/chentoast/marks.nvim)
- [vim-bookmarks](https://github.com/MattesGroeger/vim-bookmarks)
