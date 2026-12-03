-- Platform adapter abstraction for Windows, macOS, and Linux.
-- Isolates OS-specific path, home directory, drive enumeration, and cache logic.
local platform = {}

local mp = require("mp")
local utils = require("mp.utils")

local name = mp.get_property("platform") or "windows"
local sep = package.config:sub(1, 1)

function platform.name()
    return name
end

function platform.is_windows()
    return name == "windows" or sep == "\\"
end

function platform.is_macos()
    return name == "darwin"
end

function platform.is_linux()
    return not platform.is_windows() and not platform.is_macos()
end

function platform.path_sep()
    return sep
end

function platform.normalize_path(p)
    if type(p) ~= "string" then return "" end
    p = p:gsub("\\", "/"):gsub("/+", "/")
    return platform.is_windows() and p:lower() or p
end

function platform.home_dir()
    if platform.is_windows() then
        return os.getenv("USERPROFILE") or os.getenv("HOME") or ""
    end
    return os.getenv("HOME") or ""
end

function platform.cache_dir()
    local dir = mp.command_native({"expand-path", "~~cache/"})
    if dir and dir ~= "" and utils.file_info(dir) then
        return dir
    end
    return os.getenv("TEMP") or os.getenv("TMPDIR") or (platform.is_windows() and "C:\\Windows\\Temp" or "/tmp")
end

function platform.standard_locations()
    local home = platform.home_dir()
    if home == "" then return {} end
    local videos_dir = platform.is_macos() and "Movies" or "Videos"
    return {
        { key = "loc_downloads", path = utils.join_path(home, "Downloads"), icon = "menu_folder" },
        { key = "loc_videos",    path = utils.join_path(home, videos_dir),  icon = "menu_folder" },
        { key = "loc_desktop",   path = utils.join_path(home, "Desktop"),   icon = "menu_folder" },
        { key = "loc_music",     path = utils.join_path(home, "Music"),     icon = "audio" },
    }
end

function platform.list_roots(locale)
    local out = {}
    if platform.is_windows() then
        local disk_lbl = (locale and locale.local_disk) or "Local Disk"
        for b = string.byte("A"), string.byte("Z") do
            local letter = string.char(b)
            local root = letter .. ":\\"
            if utils.file_info(root) then
                out[#out + 1] = {
                    label = disk_lbl .. " (" .. letter .. ":)",
                    path = root,
                }
            end
        end
    else
        local home = platform.home_dir()
        if home ~= "" and utils.file_info(home) then
            out[#out + 1] = { label = "Home (~)", path = home }
        end
        if utils.file_info("/") then
            out[#out + 1] = { label = "Root (/)", path = "/" }
        end
        for _, mnt in ipairs({ "/Volumes", "/mnt", "/media" }) do
            if utils.file_info(mnt) then
                out[#out + 1] = { label = mnt, path = mnt }
            end
        end
    end
    return out
end

function platform.default_browse_dir(ctx, current_dir)
    if current_dir and current_dir ~= "" then return current_dir end
    local st = ctx and ctx.state
    if st and st.last_browse_dir and utils.file_info(st.last_browse_dir) then
        return st.last_browse_dir
    end
    local home = platform.home_dir()
    local fallback_root = platform.is_windows() and "C:\\" or "/"
    local videos_dir = platform.is_macos() and "Movies" or "Videos"
    local candidates = {
        home ~= "" and utils.join_path(home, "Downloads") or nil,
        home ~= "" and utils.join_path(home, videos_dir) or nil,
        home ~= "" and home or nil,
        mp.get_property("working-directory", fallback_root),
        fallback_root,
    }
    for _, p in ipairs(candidates) do
        if p and p ~= "" and utils.file_info(p) then
            return p
        end
    end
    return fallback_root
end

return platform
