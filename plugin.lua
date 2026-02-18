-- Notes Plugin - Base Implementation
-- Provides note creation, viewing, and deletion functionality

-- ============================================================================
-- Plugin Configuration (can be overridden via merge)
-- ============================================================================

local default_config = {
    storage_dir = "~/.syntropy-notes"
}

-- ============================================================================
-- Utility Functions
-- ============================================================================

-- Shell escape: wraps string in single quotes and escapes any single quotes
local function shell_escape(str)
    return "'" .. str:gsub("'", "'\\''") .. "'"
end

-- ============================================================================
-- Path Management Functions
-- ============================================================================

local function get_storage_dir()
    -- Access the merged plugin config from globals at runtime
    -- This ensures we get the overridden value if present
    local plugin = notes  -- Plugin is stored in globals with its name
    local config = plugin.config or default_config
    return syntropy.expand_path(config.storage_dir)
end

local function ensure_storage_dir_exists()
    local dir = get_storage_dir()
    local output, exit_code = syntropy.shell("mkdir -p " .. shell_escape(dir))
    if exit_code ~= 0 then
        return "Failed to create storage directory: " .. output, 1
    end
    return nil
end

local function get_note_path(filename)
    return get_storage_dir() .. "/" .. filename
end

-- ============================================================================
-- File Operations
-- ============================================================================

local function list_notes()
    local dir = get_storage_dir()

    -- Check if directory exists
    local _, exit_code = syntropy.shell("test -d " .. shell_escape(dir))
    if exit_code ~= 0 then
        return {}
    end

    -- List .txt files sorted by modification time (newest first)
    local output, exit_code = syntropy.shell("ls -t " .. shell_escape(dir) .. "/*.txt 2>/dev/null")

    if exit_code ~= 0 or not output or output == "" then
        return {}
    end

    local notes = {}
    for line in output:gmatch("[^\r\n]+") do
        local filename = line:match("([^/]+)$")
        if filename then
            table.insert(notes, filename)
        end
    end

    return notes
end

local function generate_note_filename()
    local timestamp = os.date("%Y-%m-%d_%H%M%S")
    return timestamp .. "_note.txt"
end

local function create_new_note()
    -- Ensure storage directory exists
    local err = ensure_storage_dir_exists()
    if err then
        return err
    end

    -- Generate temp file path
    local timestamp = os.date("%Y%m%d_%H%M%S")
    local temp_path = "/tmp/syntropy_note_" .. timestamp .. ".txt"

    -- Create empty temp file
    local _, exit_code = syntropy.shell("touch " .. shell_escape(temp_path))
    if exit_code ~= 0 then
        return "Failed to create temp file", 1
    end

    -- Open editor
    local editor_code = syntropy.invoke_editor(temp_path)

    -- Check if user cancelled (non-zero exit code)
    if editor_code ~= 0 then
        syntropy.shell("rm -f " .. shell_escape(temp_path))
        return "Cancelled", 1
    end

    -- Check if file has content
    local size_output, _ = syntropy.shell("stat -f%z " .. shell_escape(temp_path) .. " 2>/dev/null || stat -c%s " .. shell_escape(temp_path))
    local size = tonumber(size_output:match("%d+"))

    if not size or size == 0 then
        syntropy.shell("rm -f " .. shell_escape(temp_path))
        return "Note is empty, discarded", 1
    end

    -- Move to storage with timestamp filename
    local note_filename = generate_note_filename()
    local note_path = get_note_path(note_filename)
    local output, exit_code = syntropy.shell("mv " .. shell_escape(temp_path) .. " " .. shell_escape(note_path))

    if exit_code ~= 0 then
        syntropy.shell("rm -f " .. shell_escape(temp_path))
        return "Failed to save note: " .. output, 1
    end

    return "Note created: " .. note_filename, 0
end

local function edit_existing_note(filename)
    local path = get_note_path(filename)

    -- Check if note exists
    local _, exit_code = syntropy.shell("test -f " .. shell_escape(path))
    if exit_code ~= 0 then
        return "Note not found: " .. filename, 1
    end

    -- Open editor
    local editor_code = syntropy.invoke_editor(path)

    if editor_code ~= 0 then
        return "Editor exited with error", editor_code
    end

    return "Note updated: " .. filename, 0
end

local function read_note_content(filename)
    local path = get_note_path(filename)
    local output, exit_code = syntropy.shell("cat " .. shell_escape(path) .. " 2>/dev/null")

    if exit_code ~= 0 then
        return "Error reading note"
    end

    return output
end

local function delete_notes(filenames)
    if not filenames or #filenames == 0 then
        return "No notes selected for deletion", 1
    end

    local deleted = 0
    local failed = {}

    for _, filename in ipairs(filenames) do
        local path = get_note_path(filename)
        local _, exit_code = syntropy.shell("rm -f " .. shell_escape(path))

        if exit_code == 0 then
            deleted = deleted + 1
        else
            table.insert(failed, filename)
        end
    end

    if #failed > 0 then
        return "Deleted " .. deleted .. " note(s), failed to delete: " .. table.concat(failed, ", "), 1
    end

    return "Deleted " .. deleted .. " note(s)", 0
end

-- ============================================================================
-- Plugin Definition
-- ============================================================================

---@type PluginDefinition
local plugin = {
    metadata = {
        name = "notes",
        version = "1.0.0",
        icon = "N",
        description = "Create, view, and delete text notes",
        platforms = {"macos", "linux"},
    },

    config = default_config,

    tasks = {
        new = {
            name = "New Note",
            description = "Create a new note",
            suppress_success_notification = true,
            execute = function()
                return create_new_note()
            end,
        },

        notes = {
            name = "Notes",
            description = "Create or view notes",
            mode = "none",
            suppress_success_notification = true,

            item_sources = {
                notes_list = {
                    tag = "n",
                    items = function()
                        local items = {"Create new..."}

                        -- Add existing notes
                        local notes = list_notes()
                        for _, filename in ipairs(notes) do
                            -- Extract readable display name
                            local display_name = filename:gsub("_note%.txt$", ""):gsub("_", " ")
                            table.insert(items, display_name)
                        end

                        return items
                    end,

                    preview = function(item)
                        if item == "Create new..." then
                            return "Opens your editor to create a new note.\n\nNotes are saved as timestamped text files."
                        end

                        -- Convert display name back to filename and read content
                        local notes = list_notes()
                        for _, filename in ipairs(notes) do
                            local display_name = filename:gsub("_note%.txt$", ""):gsub("_", " ")
                            if display_name == item then
                                return read_note_content(filename)
                            end
                        end

                        return "Note not found"
                    end,

                    execute = function(selected_items)
                        local item = selected_items[1]

                        if item == "Create new..." then
                            return create_new_note()
                        else
                            -- Convert display name back to filename
                            local notes = list_notes()
                            for _, filename in ipairs(notes) do
                                local display_name = filename:gsub("_note%.txt$", ""):gsub("_", " ")
                                if display_name == item then
                                    return edit_existing_note(filename)
                                end
                            end
                            return "Note not found: " .. item, 1
                        end
                    end,
                },
            },
        },

        delete = {
            name = "Delete",
            description = "Delete notes",
            mode = "multi",
            execution_confirmation_message = "Are you sure you want to delete:",

            item_sources = {
                notes_list = {
                    tag = "n",
                    items = function()
                        local items = {}
                        local notes = list_notes()

                        for _, filename in ipairs(notes) do
                            -- Extract readable display name
                            local display_name = filename:gsub("_note%.txt$", ""):gsub("_", " ")
                            table.insert(items, display_name)
                        end

                        return items
                    end,

                    preview = function(item)
                        -- Convert display name back to filename and read content
                        local notes = list_notes()
                        for _, filename in ipairs(notes) do
                            local display_name = filename:gsub("_note%.txt$", ""):gsub("_", " ")
                            if display_name == item then
                                return read_note_content(filename)
                            end
                        end

                        return "Note not found"
                    end,

                    execute = function(selected_items)
                        if not selected_items or #selected_items == 0 then
                            return "No notes selected", 1
                        end

                        -- Convert display names back to filenames
                        local filenames = {}
                        local notes = list_notes()

                        for _, display_name in ipairs(selected_items) do
                            for _, filename in ipairs(notes) do
                                local item_display = filename:gsub("_note%.txt$", ""):gsub("_", " ")
                                if item_display == display_name then
                                    table.insert(filenames, filename)
                                    break
                                end
                            end
                        end

                        return delete_notes(filenames)
                    end,
                },
            },
        },
    },
}

return plugin
