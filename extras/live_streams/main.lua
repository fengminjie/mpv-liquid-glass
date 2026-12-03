-- ============================================================================
-- Live Stream Resolver Hook (via streamlink with yt-dlp fallback)
-- Companion plugin for mpv-liquid-glass.
-- Runs before mpv's ytdl_hook (priority 9 < 10) so supported live stream URLs
-- (Bilibili Live, Douyin Live, Douyu, Huya, etc.) resolve cleanly with proper
-- Referer headers, optional cookies, and user-facing error diagnostics.
-- ============================================================================

local mp = require("mp")
local msg = require("mp.msg")
local opt = require("mp.options")
local utils = require("mp.utils")

local opts = {
    enabled = true,
    hosts = "live.bilibili.com,live.douyin.com,douyu.com,huya.com",
    streamlink_path = "auto",
    ytdl_path = "yt-dlp",
    quality = "best",
    cookies_file = "~~/douyu-cookies.txt",
    bilibili_cookies_file = "~~/bilibili-cookies.txt",
    douyin_cookies_file = "~~/douyin-cookies.txt",
}

opt.read_options(opts, "live_streams")

local function escape_lua_pattern(s)
    return (s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local function parse_hosts(raw)
    local out = {}
    for host in tostring(raw or ""):gmatch("[^,]+") do
        local trimmed = host:match("^%s*(.-)%s*$"):lower()
        if trimmed ~= "" then
            out[#out + 1] = escape_lua_pattern(trimmed)
        end
    end
    return out
end

local function is_supported_live_url(url)
    if not opts.enabled or type(url) ~= "string" then return false end
    local lower = url:lower()
    if not lower:match("^https?://") then return false end
    for _, pat in ipairs(parse_hosts(opts.hosts)) do
        if lower:find(pat) then return true end
    end
    return false
end

local function detect_site(url)
    local lower = url:lower()
    if lower:find("live%.bilibili%.com") then
        return {
            id = "bilibili",
            title = "B站直播",
            referer = "https://live.bilibili.com/",
            cookies_opt = opts.bilibili_cookies_file,
        }
    elseif lower:find("live%.douyin%.com") then
        return {
            id = "douyin",
            title = "抖音直播",
            referer = "https://live.douyin.com/",
            cookies_opt = opts.douyin_cookies_file,
        }
    elseif lower:find("douyu%.com") then
        return {
            id = "douyu",
            title = "斗鱼",
            referer = "https://www.douyu.com/",
            cookies_opt = opts.cookies_file,
        }
    elseif lower:find("huya%.com") then
        return {
            id = "huya",
            title = "虎牙",
            referer = "https://www.huya.com/",
            cookies_opt = nil,
        }
    end
    return {
        id = "live",
        title = "直播",
        referer = nil,
        cookies_opt = nil,
    }
end

local function find_streamlink()
    if opts.streamlink_path and opts.streamlink_path ~= "" and opts.streamlink_path ~= "auto" then
        return mp.command_native({ "expand-path", opts.streamlink_path }) or opts.streamlink_path
    end
    local is_win = (mp.get_property("platform") == "windows") or (package.config:sub(1, 1) == "\\")
    local exe = is_win and "streamlink.exe" or "streamlink"
    local local_portable = mp.command_native({ "expand-path", "~~/streamlink/bin/" .. exe })
    if local_portable and utils.file_info(local_portable) then return local_portable end
    local home = os.getenv("USERPROFILE") or os.getenv("HOME")
    if home then
        local uv_bin = utils.join_path(home, ".local/bin/" .. exe)
        if utils.file_info(uv_bin) then return uv_bin end
    end
    if not is_win then
        for _, p in ipairs({ "/opt/homebrew/bin/streamlink", "/usr/local/bin/streamlink", "/usr/bin/streamlink" }) do
            if utils.file_info(p) then return p end
        end
    end
    return "streamlink"
end

local function append_cookies(args, cookie_spec)
    if not cookie_spec or cookie_spec == "" then return end
    local path = mp.command_native({ "expand-path", cookie_spec })
    if not path then return end
    local f = io.open(path, "r")
    if not f then return end
    for line in f:lines() do
        local trimmed = line:match("^%s*(.-)%s*$")
        if trimmed ~= "" and not trimmed:match("^#") and trimmed:find("=", 1, true) then
            args[#args + 1] = "--http-cookie"
            args[#args + 1] = trimmed
        end
    end
    f:close()
end

local function extract_first_url(stdout)
    for line in (stdout or ""):gmatch("[^\r\n]+") do
        local trimmed = line:match("^%s*(.-)%s*$")
        if trimmed:match("^https?://") then
            return trimmed
        end
    end
    return nil
end

local function resolve_via_ytdlp(url, site)
    local args = { opts.ytdl_path ~= "" and opts.ytdl_path or "yt-dlp", "--no-playlist", "-g" }
    if site.referer then
        args[#args + 1] = "--referer"
        args[#args + 1] = site.referer
    end
    args[#args + 1] = url
    local res = mp.command_native({
        name = "subprocess",
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
        args = args,
    })
    if res and res.status == 0 then
        return extract_first_url(res.stdout), nil
    end
    local err = (res and (res.stderr or res.stdout) or "yt-dlp failed"):gsub("%s+$", "")
    return nil, err
end

mp.add_hook("on_load", 9, function()
    local url = mp.get_property("stream-open-filename", "")
    if not is_supported_live_url(url) then return end

    mp.del_property("user-data/liquid-glass/online-error")
    local site = detect_site(url)
    local bin = find_streamlink()

    local function run_streamlink(with_cookies)
        local args = { bin }
        if site.referer then
            args[#args + 1] = "--http-header"
            args[#args + 1] = "Referer=" .. site.referer
        end
        local before_cookies = #args
        if with_cookies and site.cookies_opt then
            append_cookies(args, site.cookies_opt)
        end
        local used_cookies = #args > before_cookies
        args[#args + 1] = "--stream-url"
        args[#args + 1] = url
        args[#args + 1] = (opts.quality ~= "" and opts.quality or "best")
        return mp.command_native({
            name = "subprocess",
            playback_only = false,
            capture_stdout = true,
            capture_stderr = true,
            args = args,
        }), used_cookies
    end

    msg.info("Resolving live stream via streamlink (" .. site.id .. "): " .. url)
    local res, used_cookies = run_streamlink(true)
    if (not res or res.status ~= 0) and used_cookies then
        msg.info("Retrying streamlink without cookies...")
        res = run_streamlink(false)
    end

    local stream_url = (res and res.status == 0) and extract_first_url(res.stdout) or nil
    local last_err = res and (res.stderr or res.stdout) or ""

    if not stream_url and (site.id == "bilibili" or site.id == "douyin") then
        msg.info("streamlink unavailable or failed; trying yt-dlp fallback for " .. site.id)
        local yurl, yerr = resolve_via_ytdlp(url, site)
        if yurl then
            stream_url = yurl
        elseif yerr and yerr ~= "" then
            last_err = yerr
        end
    end

    if not stream_url then
        local trimmed_err = (last_err ~= "" and last_err or "Failed to resolve live stream"):gsub("%s+$", "")
        msg.warn("Live stream resolve failed for " .. url .. ": " .. trimmed_err)
        mp.set_property("user-data/liquid-glass/online-error", site.title .. " 解析失败: " .. trimmed_err:sub(1, 160))
        return
    end

    msg.info("Resolved live stream URL successfully (" .. site.id .. ").")
    mp.set_property("stream-open-filename", stream_url)
    if site.referer then
        mp.set_property("file-local-options/http-header-fields", "Referer: " .. site.referer)
    end
    local room = url:match("/([%w_%-]+)$") or url:match("/(%d+)")
    if room then
        mp.set_property("file-local-options/force-media-title", site.title .. " " .. room)
    end
end)
