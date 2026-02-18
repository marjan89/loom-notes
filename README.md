# Notes Plugin

A simple plugin for creating, viewing, and managing text notes within syntropy.

## Installation

Add to your syntropy configuration:

```toml
[plugins.syntropy-notes]
git = "https://github.com/marjan89/notes.git"
tag = "v1.0.0"
```

## Tasks

The plugin provides three tasks:

- **new** - Create a new note in your default editor
- **notes** - Browse existing notes or create a new one
- **delete** - Delete one or more notes (supports multi-selection)

## Configuration

The plugin uses a single configuration option:

```lua
{
  storage_dir = "~/.syntropy-notes"  -- Default location for notes
}
```

### Override Configuration

To customize the storage location, create an override file at:

`~/.config/syntropy/plugins/notes/plugin.lua`

```lua
return {
  config = {
    storage_dir = "~/Documents/my-notes"  -- Custom location
  }
}
```

## Storage

- Notes are stored as plain text files (`.txt`)
- Filenames use timestamp format: `YYYY-MM-DD_HHMMSS_note.txt`
- Files are automatically sorted by modification time (newest first)
- Empty notes are automatically discarded

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
