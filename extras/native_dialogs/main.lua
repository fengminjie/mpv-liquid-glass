-- ============================================================================
-- Native System File / Folder / Clipboard Dialogs
-- Companion plugin for mpv-liquid-glass.
-- Platform dispatch table: Windows implements WinForms async dialogs;
-- macOS and Linux expose clean extension stubs for osascript / zenity / kdialog.
-- ============================================================================

local mp = require("mp")
local msg = require("mp.msg")

local platform_name = mp.get_property("platform") or "windows"
local b64_chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function bytes_to_base64(bytes)
    local out = {}
    local n = #bytes
    local i = 1
    while i <= n do
        local a = bytes[i] or 0
        local b = bytes[i + 1] or 0
        local c = bytes[i + 2] or 0
        local triple = a * 65536 + b * 256 + c
        local c1 = math.floor(triple / 262144) % 64 + 1
        local c2 = math.floor(triple / 4096) % 64 + 1
        local c3 = math.floor(triple / 64) % 64 + 1
        local c4 = triple % 64 + 1
        out[#out + 1] = b64_chars:sub(c1, c1)
        out[#out + 1] = b64_chars:sub(c2, c2)
        out[#out + 1] = (i + 1 <= n) and b64_chars:sub(c3, c3) or "="
        out[#out + 1] = (i + 2 <= n) and b64_chars:sub(c4, c4) or "="
        i = i + 3
    end
    return table.concat(out)
end

local function utf8_to_utf16le_base64(str)
    local bytes = {}
    local i = 1
    local len = #str
    while i <= len do
        local b1 = str:byte(i)
        local cp
        if b1 < 0x80 then
            cp = b1
            i = i + 1
        elseif b1 < 0xE0 and i + 1 <= len then
            local b2 = str:byte(i + 1)
            cp = (b1 - 0xC0) * 64 + (b2 - 0x80)
            i = i + 2
        elseif b1 < 0xF0 and i + 2 <= len then
            local b2, b3 = str:byte(i + 1, i + 2)
            cp = ((b1 - 0xE0) * 64 + (b2 - 0x80)) * 64 + (b3 - 0x80)
            i = i + 3
        elseif i + 3 <= len then
            local b2, b3, b4 = str:byte(i + 1, i + 3)
            cp = (((b1 - 0xF0) * 64 + (b2 - 0x80)) * 64 + (b3 - 0x80)) * 64 + (b4 - 0x80)
            i = i + 4
        else
            cp = 0x3F
            i = i + 1
        end
        if cp <= 0xFFFF then
            bytes[#bytes + 1] = cp % 256
            bytes[#bytes + 1] = math.floor(cp / 256)
        else
            cp = cp - 0x10000
            local hi = 0xD800 + math.floor(cp / 1024)
            local lo = 0xDC00 + (cp % 1024)
            bytes[#bytes + 1] = hi % 256
            bytes[#bytes + 1] = math.floor(hi / 256)
            bytes[#bytes + 1] = lo % 256
            bytes[#bytes + 1] = math.floor(lo / 256)
        end
    end
    return bytes_to_base64(bytes)
end

local function invoke_ps_async(ps_body, on_stdout)
    local was_ontop = mp.get_property_native("ontop")
    if was_ontop then mp.set_property_native("ontop", false) end

    local full_script = table.concat({
        "$ProgressPreference = 'SilentlyContinue'",
        "[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)",
        ps_body,
    }, "\n")
    local encoded = utf8_to_utf16le_base64(full_script)

    mp.command_native_async({
        name = "subprocess",
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
        args = { "powershell", "-NoProfile", "-STA", "-OutputFormat", "Text", "-EncodedCommand", encoded },
    }, function(success, res, err)
        if was_ontop then mp.set_property_native("ontop", true) end
        if not success then
            msg.error("native_dialogs subprocess failed: " .. tostring(err))
            return
        end
        if res and res.stderr and res.stderr ~= "" then
            msg.warn("native_dialogs stderr: " .. res.stderr)
        end
        if res and res.status == 0 and res.stdout and res.stdout ~= "" then
            on_stdout(res.stdout)
        end
    end)
end

local function with_winforms_owner(inner_ps)
    return [[
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$owner = New-Object System.Windows.Forms.Form
$owner.TopMost = $true
$owner.ShowInTaskbar = $false
$owner.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$owner.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$owner.Size = New-Object System.Drawing.Size(1, 1)
$owner.Opacity = 0
$owner.Show()
$owner.Activate()
try {
]] .. inner_ps .. [[
} finally {
    $owner.Close()
    $owner.Dispose()
}
]]
end

local adapters = {}

adapters.windows = {
    open = function()
        invoke_ps_async(with_winforms_owner([[
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Title = "Open Media"
    $ofd.Multiselect = $true
    $ofd.Filter = "Media Files|*.mkv;*.mp4;*.avi;*.mov;*.webm;*.wmv;*.gif;*.m4v;*.flv;*.mpg;*.mpeg;*.vob;*.ogv;*.3gp;*.ts;*.divx;*.mp3;*.flac;*.aac;*.ogg;*.wav;*.m4a;*.opus;*.wma;*.mka;*.m3u;*.m3u8|All Files|*.*"
    if ($ofd.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
        $ofd.FileNames -join "`n"
    }
]]), function(stdout)
            local first = true
            for filename in string.gmatch(stdout, "[^\r\n]+") do
                if filename ~= "" then
                    mp.commandv("loadfile", filename, first and "replace" or "append")
                    first = false
                end
            end
        end)
    end,

    open_folder = function()
        invoke_ps_async(with_winforms_owner([[
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.Description = "Select Media Folder"
    if ($fbd.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
        $fbd.SelectedPath
    }
]]), function(stdout)
            local dir = stdout:match("[^\r\n]+")
            if dir and dir ~= "" then
                mp.commandv("loadfile", dir, "replace")
            end
        end)
    end,

    clipboard = function()
        invoke_ps_async([[
$txt = Get-Clipboard -Raw
if ($txt) { $txt.Trim() }
]], function(stdout)
            local target = stdout:match("[^\r\n]+")
            if target and target ~= "" then
                target = target:gsub('^"(.*)"$', "%1")
                mp.commandv("loadfile", target, "replace")
            else
                mp.osd_message("Clipboard is empty", 2)
            end
        end)
    end,

    add_subtitle = function()
        invoke_ps_async(with_winforms_owner([[
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Title = "Select External Subtitle"
    $ofd.Multiselect = $false
    $ofd.Filter = "Subtitle Files|*.srt;*.ass;*.ssa;*.sub;*.idx;*.sup;*.vtt|All Files|*.*"
    if ($ofd.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
        $ofd.FileName
    }
]]), function(stdout)
            local filename = stdout:match("[^\r\n]+")
            if filename and filename ~= "" then
                mp.commandv("sub-add", filename, "select")
            end
        end)
    end,

    add_audio = function()
        invoke_ps_async(with_winforms_owner([[
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Title = "Select External Audio"
    $ofd.Multiselect = $false
    $ofd.Filter = "Audio Files|*.mp3;*.flac;*.aac;*.ogg;*.wav;*.m4a;*.opus;*.wma;*.mka;*.ac3|All Files|*.*"
    if ($ofd.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
        $ofd.FileName
    }
]]), function(stdout)
            local filename = stdout:match("[^\r\n]+")
            if filename and filename ~= "" then
                mp.commandv("audio-add", filename, "select")
            end
        end)
    end,
}

local function stub_adapter(name)
    return setmetatable({}, {
        __index = function(_, action)
            return function()
                msg.warn(string.format("native_dialogs: '%s' is not implemented on %s", tostring(action), name))
                mp.osd_message("System dialog is not configured for " .. name, 2)
            end
        end,
    })
end

local function invoke_cmd_async(args, on_stdout)
    local was_ontop = mp.get_property_native("ontop")
    if was_ontop then mp.set_property_native("ontop", false) end

    mp.command_native_async({
        name = "subprocess",
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
        args = args,
    }, function(success, res, err)
        if was_ontop then mp.set_property_native("ontop", true) end
        if not success then
            msg.error("native_dialogs subprocess failed: " .. tostring(err))
            return
        end
        if res and res.status == 0 and res.stdout and res.stdout ~= "" then
            on_stdout(res.stdout)
        end
    end)
end

local function load_picked_lines(stdout)
    local files = {}
    for line in stdout:gmatch("[^\r\n]+") do
        if line ~= "" then files[#files + 1] = line end
    end
    if #files == 0 then return end
    mp.commandv("loadfile", files[1], "replace")
    for i = 2, #files do
        mp.commandv("loadfile", files[i], "append")
    end
    mp.set_property_bool("pause", false)
end

adapters.darwin = {
    open = function()
        local script = [[
set picked to choose file with prompt "Open Media Files" with multiple selections allowed
set out to ""
repeat with f in picked
    set out to out & (POSIX path of f) & linefeed
end repeat
return out
]]
        invoke_cmd_async({ "osascript", "-e", script }, load_picked_lines)
    end,

    open_folder = function()
        local script = 'POSIX path of (choose folder with prompt "Open Folder")'
        invoke_cmd_async({ "osascript", "-e", script }, function(stdout)
            local folder = stdout:match("[^\r\n]+")
            if folder and folder ~= "" then
                mp.commandv("loadfile", folder, "replace")
                mp.set_property_bool("pause", false)
            end
        end)
    end,

    clipboard = function()
        local native_clip = mp.get_property("clipboard/text")
        if native_clip and native_clip ~= "" then
            local url = native_clip:match("^%s*(.-)%s*$")
            if url ~= "" then
                mp.osd_message("Opening clipboard: " .. url, 2.5)
                mp.commandv("loadfile", url, "replace")
                mp.set_property_bool("pause", false)
                return
            end
        end
        invoke_cmd_async({ "pbpaste" }, function(stdout)
            local url = stdout:match("^%s*(.-)%s*$")
            if url and url ~= "" then
                mp.osd_message("Opening clipboard: " .. url, 2.5)
                mp.commandv("loadfile", url, "replace")
                mp.set_property_bool("pause", false)
            else
                mp.osd_message("Clipboard is empty", 2)
            end
        end)
    end,

    add_subtitle = function()
        local script = 'POSIX path of (choose file with prompt "Select External Subtitle" of type {"srt", "ass", "ssa", "sub", "vtt", "sup", "idx"})'
        invoke_cmd_async({ "osascript", "-e", script }, function(stdout)
            local filename = stdout:match("[^\r\n]+")
            if filename and filename ~= "" then
                mp.commandv("sub-add", filename, "select")
            end
        end)
    end,

    add_audio = function()
        local script = 'POSIX path of (choose file with prompt "Select External Audio" of type {"mp3", "flac", "aac", "ogg", "wav", "m4a", "opus", "mka", "ac3"})'
        invoke_cmd_async({ "osascript", "-e", script }, function(stdout)
            local filename = stdout:match("[^\r\n]+")
            if filename and filename ~= "" then
                mp.commandv("audio-add", filename, "select")
            end
        end)
    end,
}

adapters.linux = stub_adapter("Linux")

local active = adapters[platform_name] or adapters.linux

local function dispatch(action)
    return function()
        local fn = active[action]
        if fn then fn() end
    end
end

mp.add_key_binding(nil, "open", dispatch("open"))
mp.add_key_binding(nil, "open-folder", dispatch("open_folder"))
mp.add_key_binding(nil, "clipboard", dispatch("clipboard"))
mp.add_key_binding(nil, "add_subtitle", dispatch("add_subtitle"))
mp.add_key_binding(nil, "add_audio", dispatch("add_audio"))

mp.register_script_message("open", dispatch("open"))
mp.register_script_message("open-folder", dispatch("open_folder"))
mp.register_script_message("clipboard", dispatch("clipboard"))
mp.register_script_message("add_subtitle", dispatch("add_subtitle"))
mp.register_script_message("add_audio", dispatch("add_audio"))
