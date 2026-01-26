# Contributing

Thank you for considering contributing to phantom.nvim.

## Git Workflow

1. Fork the repository
2. Create your feature/bugfix branch: `git checkout -b feature-123/your-feature`
   - The number should reference the issue you're working on
3. Use [conventional commit format](https://www.conventionalcommits.org/en/v1.0.0/)
   - Check `git log` for examples
   - Keep a clean, followable commit history
4. Open a PR to main

## Local Development

Point to your local clone with lazy.nvim:

```lua
{
  dir = "~/phantom.nvim",
  opts = {},
}
```

## Module Structure

| Module | Purpose |
|--------|---------|
| `api.lua` | User-facing API functions |
| `config.lua` | Configuration options |
| `display.lua` | Signs, annotations, highlights |
| `hooks.lua` | Event hook registry for extensibility |
| `init.lua` | Plugin bootstrap |
| `navigation.lua` | Moving between annotations |
| `persistence.lua` | Disk storage, git branch handling |
| `restoration.lua` | Restoring annotations on buffer load |
| `sidekick.lua` | Sidekick.nvim integration |
| `store.lua` | In-memory bookmark operations, indexing |
| `utils.lua` | Helper functions |
| `picker/` | Picker integrations (snacks, telescope, fzf, fallback) |

Adhere to these separations when adding new functionality.

## Testing

We use [plenary.nvim](https://github.com/nvim-lua/plenary.nvim) busted for testing.

Run tests locally:

```bash
./scripts/test
```

Run a specific test file:

```bash
nvim --headless -c "PlenaryBustedFile tests/groups_tags_spec.lua"
```

Please add tests for significant changes. Run tests before opening a PR.
