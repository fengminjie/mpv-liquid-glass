-- Media metadata dictionaries, filesystem browsing, sorting, and recent history persistence.
local media_fs = {}

local mp = require("mp")
local utils = require("mp.utils")
local platform = require("core.platform")

media_fs.lang_names = {
    en = "English", eng = "English", ja = "Japanese", jpn = "Japanese", es = "Spanish", spa = "Spanish",
    fr = "French", fre = "French", fra = "French", de = "German", ger = "German", deu = "German",
    it = "Italian", ita = "Italian", pt = "Portuguese", por = "Portuguese", ru = "Russian", rus = "Russian",
    zh = "Chinese", chi = "Chinese", zho = "Chinese", ko = "Korean", kor = "Korean", ar = "Arabic", ara = "Arabic",
    hi = "Hindi", hin = "Hindi", nl = "Dutch", dut = "Dutch", nld = "Dutch", sv = "Swedish", swe = "Swedish",
    no = "Norwegian", nor = "Norwegian", da = "Danish", dan = "Danish", fi = "Finnish", fin = "Finnish",
    pl = "Polish", pol = "Polish", tr = "Turkish", tur = "Turkish", el = "Greek", gre = "Greek", ell = "Greek",
    he = "Hebrew", heb = "Hebrew", th = "Thai", tha = "Thai", vi = "Vietnamese", vie = "Vietnamese",
    id = "Indonesian", ind = "Indonesian", ms = "Malay", may = "Malay", msa = "Malay", uk = "Ukrainian",
    ukr = "Ukrainian", cs = "Czech", cze = "Czech", ces = "Czech", hu = "Hungarian", hun = "Hungarian",
    ro = "Romanian", rum = "Romanian", ron = "Romanian", fa = "Persian", per = "Persian", fas = "Persian",
    bn = "Bengali", ben = "Bengali", ta = "Tamil", tam = "Tamil", te = "Telugu", tel = "Telugu",
    tl = "Tagalog", tgl = "Tagalog", fil = "Filipino", ca = "Catalan", cat = "Catalan",
}

media_fs.codec_names = {
    eac3 = "E-AC-3", ac3 = "AC-3", aac = "AAC", opus = "Opus", flac = "FLAC", truehd = "TrueHD", dts = "DTS",
    mp3 = "MP3", vorbis = "Vorbis", alac = "ALAC", mp2 = "MP2", pcm_s16le = "PCM", pcm_s24le = "PCM",
    ass = "ASS", ssa = "SSA", subrip = "SRT", srt = "SRT", hdmv_pgs_subtitle = "PGS", pgssub = "PGS",
    webvtt = "WebVTT", dvd_subtitle = "VobSub", dvdsub = "VobSub", mov_text = "Text", text = "Text",
}

media_fs.SPEEDS = { 0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2 }

function media_fs.ext_set(list)
    local set = {}
    for ext in list:gmatch("%w+") do set[ext] = true end
    return set
end

media_fs.MEDIA_EXTS = {
    video = media_fs.ext_set("mkv mp4 m4v avi mov webm wmv flv ts m2ts mts mpg mpeg vob ogv 3gp rmvb asf f4v divx y4m"),
    audio = media_fs.ext_set("mp3 flac m4a aac ogg oga opus wav wv ape aiff aif wma mka dsf dff"),
    image = media_fs.ext_set("jpg jpeg png webp gif bmp tif tiff avif heic heif jxl"),
    sub   = media_fs.ext_set("srt ass ssa sub idx sup vtt smi lrc"),
}

function media_fs.ext_of(name)
    return (name:match("%.([^%.]+)$") or ""):lower()
end

function media_fs.natural_sort(names)
    local keys = {}
    for _, n in ipairs(names) do
        keys[n] = n:lower():gsub("%d+", function(d) return ("0"):rep(math.max(0, 12 - #d)) .. d end)
    end
    table.sort(names, function(a, b)
        if keys[a] ~= keys[b] then return keys[a] < keys[b] end
        return a < b
    end)
    return names
end

function media_fs.same_path(a, b)
    return platform.normalize_path(a) == platform.normalize_path(b)
end

function media_fs.current_file()
    local path = mp.get_property("path")
    if not path or path:find("^%a[%w+.-]*://") then return nil end
    path = utils.join_path(mp.get_property("working-directory", ""), path)
    local dir = utils.split_path(path)
    return path, dir
end

function media_fs.media_kind()
    local path = media_fs.current_file()
    local ext = path and media_fs.ext_of(path) or ""
    if media_fs.MEDIA_EXTS.audio[ext] then return "audio" end
    if media_fs.MEDIA_EXTS.image[ext] then return "image" end
    return "video"
end

function media_fs.dir_name(dir)
    if not dir or dir == "" then return "" end
    local trimmed = dir:gsub("[/\\]+$", "")
    if trimmed == "" then return "/" end
    return trimmed:match("[^/\\]+$") or dir
end

function media_fs.parent_dir(dir)
    local trimmed = dir:gsub("[/\\]+$", "")
    if trimmed == "" or trimmed:match("^%a:$") then return nil end
    local parent = utils.split_path(trimmed)
    if parent == "" or parent == "./" or media_fs.same_path(parent, dir) then return nil end
    return parent
end

function media_fs.list_files_matching(dir, pred)
    local out = {}
    for _, f in ipairs(utils.readdir(dir, "files") or {}) do
        if f:sub(1, 1) ~= "." and pred(media_fs.ext_of(f)) then
            out[#out + 1] = f
        end
    end
    return media_fs.natural_sort(out)
end

function media_fs.list_media(dir, kind)
    if kind == "media" then
        return media_fs.list_files_matching(dir, function(e)
            return media_fs.MEDIA_EXTS.video[e] or media_fs.MEDIA_EXTS.audio[e]
        end)
    end
    local exts = media_fs.MEDIA_EXTS[kind]
    return exts and media_fs.list_files_matching(dir, function(e) return exts[e] end) or {}
end

function media_fs.list_folders(dir)
    local out = {}
    for _, d in ipairs(utils.readdir(dir, "dirs") or {}) do
        if not d:find("^[.$]") and d ~= "System Volume Information" and d ~= "Recovery" then
            out[#out + 1] = d
        end
    end
    return media_fs.natural_sort(out)
end

function media_fs.same_group_files(files, picked)
    local ext = media_fs.ext_of(picked)
    local is_audio = media_fs.MEDIA_EXTS.audio[ext] == true
    local out, idx = {}, 1
    for _, f in ipairs(files) do
        local f_audio = media_fs.MEDIA_EXTS.audio[media_fs.ext_of(f)] == true
        if f_audio == is_audio then
            out[#out + 1] = f
            if f == picked then idx = #out end
        end
    end
    return out, idx
end

function media_fs.play_folder(dir, files, index)
    local target = utils.join_path(dir, files[index])
    local path = media_fs.current_file()
    if path and media_fs.same_path(path, target) then
        mp.commandv("playlist-clear")
    else
        mp.commandv("loadfile", target, "replace")
    end
    for i = 1, index - 1 do
        mp.commandv("loadfile", utils.join_path(dir, files[i]), "insert-at", tostring(i - 1))
    end
    for i = index + 1, #files do
        mp.commandv("loadfile", utils.join_path(dir, files[i]), "append")
    end
    mp.set_property_bool("pause", false)
end

function media_fs.strip_ext(name)
    return (name:gsub("%.[%w]+$", ""))
end

function media_fs.read_recent_entries()
    local rpath = mp.command_native({"expand-path", "~~/recent.json"})
    local f = rpath and io.open(rpath, "r")
    if not f then return nil, rpath end
    local raw = f:read("*all")
    f:close()
    local entries = utils.parse_json(raw)
    return type(entries) == "table" and entries or {}, rpath
end

function media_fs.write_recent_entries(rpath, entries)
    if not rpath then return false end
    local f = io.open(rpath, "w")
    if not f then return false end
    f:write(#entries > 0 and utils.format_json(entries) or "[]")
    f:close()
    return true
end

function media_fs.lang_name(code)
    if not code or code == "" then return nil end
    return media_fs.lang_names[code:lower()] or code:upper()
end

function media_fs.channel_name(n)
    if not n or n <= 0 then return nil end
    return ({"Mono", "Stereo", "3.0", "4.0", "5.0", "5.1", "6.1", "7.1"})[n] or (n .. " ch")
end

function media_fs.plain_time(sec)
    sec = math.max(0, math.floor(sec or 0))
    local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
    return h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%d:%02d", m, s)
end

function media_fs.esc(text)
    return mp.command_native({"escape-ass", tostring(text or "")})
end

function media_fs.speed_label(v)
    return string.format("%g×", v)
end

function media_fs.glyph_of(marker)
    return marker and marker:sub(2, -2) or nil
end

return media_fs
