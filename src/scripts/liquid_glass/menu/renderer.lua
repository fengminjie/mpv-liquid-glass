-- Liquid Glass menu geometry calculation, animation, ASS rendering, and cover thumbnails.
local renderer = {}
local slider = require("ui.slider")

local function menu_styles(ctx)
    local M = ctx.math
    local ui_font = ctx.ui_font
    local muted = M.osc_color_convert(ctx.user_opts.muted_text_color)
    local selected_style = ctx.glass_look.contrast
        and string.format("{\\bord0\\shad0\\blur0\\fn%s%s\\1c&H%s&}", ui_font.semibold, ui_font.semibold_b, ctx.glass_look.selected_ink_bgr)
        or string.format("{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\fn%s%s\\1c&HFFFFFF&}", ui_font.semibold, ui_font.semibold_b)
    return {
        heading = ctx.osc_styles.glass_heading,
        label = string.format("{\\bord0.22\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\fn%s%s\\1c&HFFFFFF&}", ui_font.medium, ui_font.medium_b),
        selected = selected_style,
        value = string.format("{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\fn%s%s\\1c&HFFFFFF&}", ui_font.semibold, ui_font.semibold_b),
        tick = string.format("{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\fn%s%s\\1c&HFFFFFF&}", ui_font.medium, ui_font.medium_b),
        meta = string.format("{\\bord0.20\\3c&H000000&\\3a&H80&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H48&\\b0\\fn%s\\1c&H%s&}", ui_font.regular, muted),
    }
end

local function fit_label(ctx, item, avail, style)
    if item.fit_w == avail and item.fit_style == style then return item.fit end
    local M = ctx.math
    local esc = ctx.media_fs.esc
    item.fit_w, item.fit_style = avail, style
    item.fit = item.label
    if not item.raw or M.estimate_text_width(ctx, item.label, style) <= avail then return item.fit end

    local starts = {}
    for p in item.raw:gmatch("()[^\128-\191]") do starts[#starts + 1] = p end
    local lo, hi = 1, #starts
    item.fit = esc("…")
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        local cut = esc((item.raw:sub(1, starts[mid] - 1):gsub("[%s%.%-_]+$", "")) .. "…")
        if M.estimate_text_width(ctx, cut, style) <= avail then
            item.fit, lo = cut, mid + 1
        else
            hi = mid - 1
        end
    end
    return item.fit
end

function renderer.menu_geometry(ctx, m)
    local ms = ctx.menu_state
    m = m or ms.active
    if not m then return nil end
    if m.closing then return m.geo end
    if m.geo and m.geo_frame == ms.frame then return m.geo end

    local CFG = ctx.menu_prov.CFG
    local M = ctx.math
    local state = ctx.state
    local user_opts = ctx.user_opts
    local W, H = ctx.osc_param.playresx, ctx.osc_param.playresy
    local st = menu_styles(ctx)
    local fs_label = "{\\fs" .. CFG.fs .. "}"
    local fs_meta = "{\\fs" .. CFG.meta_fs .. "}"

    local widest = m.title and (M.estimate_text_width(ctx, m.title, st.heading) + (m.back and 24 or 0)) or 0
    if m.header then
        widest = widest + M.estimate_text_width(ctx, m.header.label, st.meta .. "{\\fs" .. CFG.meta_fs .. "}") + 40
    end

    local sized = m.items
    if #sized > 16 then
        if not m.longest then
            local order = {}
            for i = 1, #sized do order[i] = sized[i] end
            table.sort(order, function(a, b) return #a.label + #(a.meta or "") > #b.label + #(b.meta or "") end)
            m.longest = {}
            for j = 1, math.min(12, #order) do m.longest[j] = order[j] end
        end
        sized = m.longest
    end

    m.theme_label_w = 0
    for _, item in ipairs(sized) do
        local ctrl_w = 0
        if item.theme_id then
            m.theme_label_w = math.max(m.theme_label_w, M.estimate_text_width(ctx, item.label, st.selected .. fs_label) + 24)
        end
        if item.toggle then
            ctrl_w = 48
        end
        if item.segmented then
            local opts = item.segmented.options
            if opts and #opts >= 2 then
                local max_opt_w = 0
                for _, opt in ipairs(opts) do
                    local ow = M.estimate_text_width(ctx, opt.label, st.selected .. fs_label)
                    if ow > max_opt_w then max_opt_w = ow end
                end
                local seg_w = (max_opt_w + 18) * #opts + 8
                if seg_w > widest then widest = seg_w end
            else
                local lw = M.estimate_text_width(ctx, item.segmented.left_label, st.selected .. fs_label)
                local rw = M.estimate_text_width(ctx, item.segmented.right_label, st.selected .. fs_label)
                local seg_w = math.max(lw, rw) * 2 + 44
                if seg_w > widest then widest = seg_w end
            end
        end
        local selected = item.active and not item.toggle and (not item.slider or item.theme_id)
        local w = M.estimate_text_width(ctx, item.label, (selected and st.selected or st.label) .. fs_label)
            + (item.meta and (M.estimate_text_width(ctx, item.meta, (selected and st.selected or st.meta) .. fs_meta) + 20) or 0)
            + (item.submenu and 18 or 0)
            + ctrl_w
            + (item.on_delete and 32 or 0)
        if w > widest then widest = w end
    end

    local compact_panel = (m.kind == "tracks" or m.kind == "enhance" or m.kind == "more") and not m.workspace and not m.panel_width
    local pad_x = compact_panel and 8 or CFG.pad
    local pad_y = compact_panel and 10 or CFG.pad
    local has_tall_slider = false
    local inline_lbl_max = 0
    for _, item in ipairs(m.items) do
        if item.slider then
            if item.slider.inline then
                local lw = M.estimate_text_width(ctx, item.label, st.label .. fs_label)
                if lw > inline_lbl_max then inline_lbl_max = lw end
            else
                has_tall_slider = true
            end
        end
    end
    m.inline_slider_lbl_w = inline_lbl_max > 0 and math.max(54, math.min(86, math.ceil(inline_lbl_max) + 8)) or nil

    local lead = m.covers and (CFG.COVER_X + CFG.COVER_W + CFG.COVER_GAP + 2) or m.icons and 40 or 12
    local w
    if compact_panel then
        w = math.floor(math.min(W - 24, 268))
    else
        w = math.floor(math.min(W - 24, math.max(200, math.min(widest + lead + 2 * CFG.pad + 18, 440))))
        if has_tall_slider then w = math.max(w, math.min(312, W - 24)) end
    end
    if m.panel_width and state.panel_rect then
        w = math.floor(state.panel_rect.x2 - state.panel_rect.x1)
    end
    local columns, gap = 1, 0
    if m.solo then w = math.min(W - 24, math.max(w, 320)) end
    local header = m.title and (compact_panel and (CFG.header_h + 10) or CFG.header_h) or pad_y
    local at = m.at
    local ax, ay, avail, floor_y = W / 2, H - 120, nil, nil
    local panel, wc = state.panel_rect, state.wc_rect
    local deck_floor = panel and panel.y1 - 10
    local ceiling = 12
    if m.kind == "sound_modes" and not m.workspace and deck_floor
        and deck_floor - ceiling < header + #m.items * m.row_h + CFG.pad then
        local grid_w = math.ceil(2 * (widest + lead + 10) + 2 * CFG.pad + 4)
        if grid_w <= W - 24 then
            columns, gap, w = 2, 4, math.max(w, grid_w)
        end
    end
    local total_rows = math.ceil(#m.items / columns)
    local compact_settings = (m.kind == "settings" or m.kind == "more") and H <= 400 and deck_floor and not m.workspace
    if compact_settings then
        if wc and 12 + w + 6 > wc.x1 then ceiling = math.max(ceiling, wc.y2 + 6) end
        if user_opts.sub_margins and state.osc_adjusted_subpos and ctx.mp.get_property_number("sid")
            and ctx.mp.get_property_bool("sub-visibility", true) then
            -- Reserve two subtitle lines for the lifetime of the open menu, including pauses between cues.
            local line_h = H / 720 * ctx.mp.get_property_number("sub-font-size", 55) * ctx.mp.get_property_number("sub-scale", 1)
            local subtitle_top = H * state.osc_adjusted_subpos / 100 - 2 * line_h - 6
            local two_materials = ceiling + header + 2 * m.row_h + CFG.pad
            deck_floor = math.min(deck_floor, math.max(two_materials, subtitle_top))
        end
    end

    if m.workspace then
        floor_y = H - 18
        w = math.min(user_opts.panel_max_width > 0 and user_opts.panel_max_width or 600, W - 36)
        avail = math.max(m.row_h, H - 70 - header - CFG.pad)
    elseif at then
        floor_y = H - 12
        local p, sb = state.panel_rect, state.seekbar_element
        if p then floor_y = deck_floor
        elseif sb and sb.hitbox then floor_y = sb.hitbox.y1 - 10 end
        if at.up == nil then
            local full = header + total_rows * m.row_h + (total_rows - 1) * gap + CFG.pad
            for _, item in ipairs(m.items) do
                if item.sep then full = full + CFG.sep_h end
            end
            local y = math.min(at.y, floor_y)
            at.up = full > floor_y - y
            at.edge = (at.up and full > y - ceiling) and floor_y or y
            at.left = at.x + w > W - 12
        end
        if m.row_y then
            avail = floor_y - ceiling - header - CFG.pad
        else
            avail = (at.up and at.edge - ceiling or floor_y - at.edge) - header - CFG.pad
        end
    else
        local anchor = ctx.elem_mod.visible_menu_anchor(ctx, m.anchor)
        if anchor then
            ax = (anchor.hitbox.x1 + anchor.hitbox.x2) / 2
            ay = anchor.hitbox.y1
        end
        local p = state.panel_rect
        if p then ay = deck_floor + 10
        elseif state.seekbar_element and state.seekbar_element.hitbox then
            ay = math.min(ay, state.seekbar_element.hitbox.y1)
        end
        avail = ay - 10 - ceiling - header - CFG.pad
    end

    local most = (m.kind == "context" or m.workspace) and #m.items or math.max(3, user_opts.menu_max_items)
    local rows = math.min(total_rows, most, math.max(1, math.floor((avail + gap) / (m.row_h + gap))))
    local max_scroll = (total_rows - rows) * columns
    local scrolls = max_scroll > 0
    m.scroll = math.max(0, math.min(max_scroll, m.scroll - m.scroll % columns))
    if m.keyboard and m.hover and m.hover > 0 then
        local first_in_row = math.floor((m.hover - 1) / columns) * columns
        m.scroll = math.max(first_in_row - (rows - 1) * columns, math.min(first_in_row, m.scroll))
    end

    local ys, y = {}, 0
    for r = 1, rows do
        local item = m.items[m.scroll + (r - 1) * columns + 1]
        if item and item.sep and not scrolls then y = y + CFG.sep_h end
        ys[r] = y
        y = y + m.row_h + (r < rows and gap or 0)
    end
    local h = header + y + pad_y

    local x, top, ox, oy
    if m.workspace then
        x = math.floor((W - w) / 2)
        top = state.home_visible and math.max(60, math.floor((H - h) / 2)) or math.max(60, H - 12 - h)
        ox, oy = x, top
    elseif at then
        x = math.max(12, math.min(W - 12 - w, at.left and at.x - w or at.x))
        if m.row_y then
            top = math.max(ceiling, math.min(floor_y - h, m.row_y - CFG.pad))
        else
            top = at.up and at.edge - h or at.edge
        end
        ox, oy = at.x, at.y
    else
        local p = state.panel_rect
        local left, right = 12, W - 12
        if p then left, right = math.max(left, p.x1), math.min(right, p.x2) end
        if m.panel_width and p then
            x = p.x1
        elseif m.anchor == "file_menu" and p then
            x = p.x1
        else
            x = m.keep_x or (ax - w / 2)
        end
        x = math.max(left, math.min(right - w, x))
        top = ay - 10 - h
        ox, oy = math.max(x + CFG.radius, math.min(x + w - CFG.radius, ax)), ay - 10
    end
    if compact_settings and wc and top < wc.y2 + 6 and top + h > wc.y1 and 12 + w + 6 <= wc.x1 then
        x = math.min(x, wc.x1 - 6 - w)
        ox = math.max(x + CFG.radius, math.min(x + w - CFG.radius, ox))
    end

    local inner_w = w - 2 * pad_x - (scrolls and 6 or 0)
    local cell_w = (inner_w - (columns - 1) * gap) / columns
    local cells = {}
    for slot = 0, math.min(rows * columns, #m.items - m.scroll) - 1 do
        local r_idx = math.floor(slot / columns) + 1
        local cx = x + pad_x + (slot % columns) * (cell_w + gap)
        local cy_top = top + header + ys[r_idx]
        cells[slot + 1] = {
            x = cx,
            y = cy_top,
            w = cell_w,
        }
    end
    -- Fixed-box in-frame selector: occupies the exact existing panel body without changing width/height
    local in_frame = nil
    if m.expanded_id then
        for idx, it in ipairs(m.items) do
            if it.selector and it.selector.id == m.expanded_id then
                local opts = it.selector.options or {}
                local body_y = top + header + 2
                local body_h = math.max(40, (top + h - pad_y) - body_y)
                local opt_h = 40
                local vis = math.max(1, math.min(#opts, math.floor(body_h / opt_h)))
                local max_sc = math.max(0, #opts - vis)
                m.expanded_scroll = math.max(0, math.min(max_sc, m.expanded_scroll or 0))
                in_frame = {
                    parent_row = idx,
                    item = it,
                    x = x + pad_x,
                    y = body_y,
                    w = inner_w,
                    h = body_h,
                    opt_h = opt_h,
                    vis = vis,
                    total = #opts,
                    max_scroll = max_sc,
                }
                break
            end
        end
    end
    m.geo = {
        x = x, y = top, w = w, h = h, rows = rows, columns = columns, cells = cells,
        top = top + header, header_h = header, pad_x = pad_x, pad_y = pad_y, compact_panel = compact_panel,
        in_frame = in_frame, scrolls = scrolls, max_scroll = max_scroll, ox = ox, oy = oy,
    }
    m.geo_frame = ms.frame
    return m.geo
end

function renderer.menu_motion(ctx, m, g)
    local M = ctx.math
    local now = ctx.mp.get_time()
    local motion = ctx.glass_look.motion
    if m.closing then
        local p = math.min(1, (now - m.closing) / 0.12)
        local f = math.floor(255 * p * p + 0.5)
        return {
            k = motion and (1 - 0.03 * p * p) or 1,
            fade = f, cfade = f, slide = 0,
            x = g.x, y = g.y, w = g.w, h = g.h, done = p >= 1,
        }
    end
    local t = now - m.t0
    local fade_in = math.floor(255 * (1 - M.ease_out(t / 0.14)) + 0.5)
    local f = m.from
    if f then
        local e = motion and M.ease_out(t / 0.24) or 1
        return {
            k = 1, fade = 0, cfade = fade_in, slide = (1 - e) * 10 * m.dir,
            x = f.x + (g.x - f.x) * e, y = f.y + (g.y - f.y) * e,
            w = f.w + (g.w - f.w) * e, h = f.h + (g.h - f.h) * e,
            done = t >= (motion and 0.26 or 0.15),
        }
    end
    return {
        k = motion and (0.94 + 0.06 * M.spring(t)) or 1,
        fade = fade_in, cfade = fade_in, slide = 0,
        x = g.x, y = g.y, w = g.w, h = g.h, done = t >= (motion and 0.6 or 0.15),
    }
end

function renderer.menu_visual_rect(ctx, m)
    local g = renderer.menu_geometry(ctx, m)
    if not g then return nil end
    local mo = renderer.menu_motion(ctx, m, g)
    local k, ox, oy = mo.k, g.ox, g.oy
    local CFG = ctx.menu_prov.CFG
    return { ox + (mo.x - ox) * k, oy + (mo.y - oy) * k, mo.w * k, mo.h * k, CFG.radius * k, 1 - mo.fade / 255, true }
end

function renderer.render_menu(ctx, master_ass, m)
    local g = renderer.menu_geometry(ctx, m)
    if not g then return end

    local CFG = ctx.menu_prov.CFG
    local ms = ctx.menu_state
    local M = ctx.math
    local surface = ctx.surface
    local theme = ctx.theme
    local shader = ctx.shader
    local icons_mod = ctx.icons_mod
    local user_opts = ctx.user_opts
    local glass_look = ctx.glass_look

    local ass = surface.batch_new()
    local st = menu_styles(ctx)
    local mo = renderer.menu_motion(ctx, m, g)
    if not mo.done and ctx.events then ctx.events.request_tick() end

    local k, fade, cfade = mo.k, mo.fade, mo.cfade
    local ox, oy = g.ox, g.oy
    local function X(x) return ox + (x - ox) * k end
    local function Y(y) return oy + (y - oy) * k end
    local function XC(x) return X(x + mo.slide) end
    local function A(a) return string.format("\\alpha&H%02X&", M.mult_alpha(a or 0, cfade)) end

    local cut = m.from and not mo.done and { X(mo.x), Y(mo.y), X(mo.x + mo.w), Y(mo.y + mo.h) } or nil
    local cut_tag = cut and string.format("\\clip(%f,%f,%f,%f)", cut[1], cut[2], cut[3], cut[4]) or ""
    local function clip_rect(x1, y1, x2, y2)
        if cut then
            x1, y1, x2, y2 = math.max(x1, cut[1]), math.max(y1, cut[2]), math.min(x2, cut[3]), math.min(y2, cut[4])
        end
        return string.format("\\clip(%f,%f,%f,%f)", x1, y1, x2, y2)
    end

    local in_vid, vleft, vtop, vright, vbottom = false
    if shader.active(ctx) then
        in_vid, vleft, vtop, vright, vbottom = shader.in_video(ctx, mo.x, mo.y, mo.x + mo.w, mo.y + mo.h, glass_look.refraction)
    end
    local partial = in_vid and vleft ~= nil
    local outside = partial and string.format("\\iclip(%.3f,%.3f,%.3f,%.3f)", vleft, vtop, vright, vbottom) or nil
    surface.glass_rect(ctx, ass, X(mo.x), Y(mo.y), mo.w * k, mo.h * k, CFG.radius * k, {
        fade = fade,
        outside = outside,
        fill_alpha = (in_vid and not partial) and theme.shader_fill_alpha(ctx, true) or theme.glass_fill_alpha(ctx, partial and 78 or nil),
        edge_alpha = (in_vid and not partial and theme.glass_lit(ctx)) and 0xFF or nil,
        shadow = not (in_vid and not partial and user_opts.glass_shadow),
        shadow_blur = 22,
        shadow_y = 10,
        shadow_alpha = 0xB0,
    })

    local pad_x = g.pad_x or CFG.pad
    local inner_x, inner_w = g.x + pad_x, g.w - 2 * pad_x - (g.scrolls and 6 or 0)
    local row_r = CFG.radius - pad_x
    local accent_bgr = glass_look.accent_bgr or "FF8800"

    local function item_surface(x, y, w, h, radius, color, alpha, outline)
        local r = math.min(radius, h / 2)
        ass:new_event()
        ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&H%s&\\1a&H%02X&%s}",
            color, M.mult_alpha(alpha, cfade), cut_tag))
        ass:pos(XC(x), Y(y))
        ass:draw_start()
        ass:round_rect_cw(0, 0, w * k, h * k, r * k)
        if outline then
            local edge = 2
            ass:round_rect_ccw(edge * k, edge * k, (w - edge) * k, (h - edge) * k, (r - edge) * k)
        end
        ass:draw_stop()
    end

    local function glass_capsule(x, y, w, h, radius, fill_color, fill_alpha, rim_alpha, rim_w, rim_color)
        local r = math.min(radius, h / 2)
        local rw = (rim_w or math.max(0.7, theme.glass_edge_width(ctx))) * k
        ass:new_event()
        ass:append(string.format("{\\rDefault\\an7\\bord%g\\shad0\\blur0\\1c&H%s&\\1a&H%02X&\\3c&H%s&\\3a&H%02X&%s}",
            rw, fill_color, M.mult_alpha(fill_alpha, cfade), rim_color or "FFFFFF", M.mult_alpha(rim_alpha, cfade), cut_tag))
        ass:pos(XC(x), Y(y))
        ass:draw_start()
        ass:round_rect_cw(0, 0, w * k, h * k, r * k)
        ass:draw_stop()
    end

    local function feedback(index, x, y, w, h, radius, selected)
        if m.hover ~= index then return end
        local focus = m.keyboard and not m.pressed
        local focus_color = selected and glass_look.selected_focus_bgr or glass_look.focus_bgr
        item_surface(x, y, w, h, radius, focus and focus_color or "FFFFFF",
            focus and 0x12 or (m.pressed == index and 0xD4 or 0xE6), focus)
    end

    local scale_tag = k ~= 1 and string.format("\\fscx%.2f\\fscy%.2f", k * 100, k * 100) or ""
    local liquid_halo = glass_look.refraction and (glass_look.soft_focus or 0) < 0.5 and not glass_look.contrast
    local function text(x, y, an, style, size, str, alpha, clip)
        local total_fade = M.mult_alpha(alpha or 0, cfade)
        if liquid_halo then
            -- Layer 1: Ambient dark halo (transparent fill so glyph strokes stay razor sharp)
            local halo_a = style == st.meta and 0x7A or 0x66
            ass:new_event()
            ass:append(string.format("{\\rDefault\\an%d%s}", an, clip or cut_tag))
            ass:pos(XC(x), Y(y))
            ass:append(style .. string.format("{\\fs%g%s\\1a&HFF&\\bord1.8\\3c&H000000&\\3a&H%02X&\\blur1.5\\shad0}",
                size, scale_tag, M.mult_alpha(halo_a, total_fade)) .. str)

            -- Layer 2: Crisp white foreground with micro-outline + light contact shadow
            local b_alpha = style == st.meta and 0x74 or 0x61
            local s_alpha = style == st.meta and 0x58 or 0x47
            ass:new_event()
            ass:append(string.format("{\\rDefault\\an%d%s}", an, clip or cut_tag))
            ass:pos(XC(x), Y(y))
            ass:append(style .. string.format("{\\fs%g%s%s\\bord0.25\\3c&H000000&\\3a&H%02X&\\blur0\\xshad0\\yshad0.7\\4c&H000000&\\4a&H%02X&}",
                size, A(alpha), scale_tag, M.mult_alpha(b_alpha, total_fade), M.mult_alpha(s_alpha, total_fade)) .. str)
            return
        end

        ass:new_event()
        ass:append(string.format("{\\rDefault\\an%d%s}", an, clip or cut_tag))
        ass:pos(XC(x), Y(y))
        if style == st.selected then
            ass:append(style .. string.format("{\\fs%g%s%s\\bord0\\shad0\\blur0}", size, A(alpha), scale_tag) .. str)
        else
            local b_alpha = style == st.meta and 0x80 or 0x78
            local s_alpha = style == st.meta and 0x48 or 0x38
            ass:append(style .. string.format("{\\fs%g%s%s\\3a&H%02X&\\4a&H%02X&}",
                size, A(alpha), scale_tag, M.mult_alpha(b_alpha, total_fade), M.mult_alpha(s_alpha, total_fade)) .. str)
        end
    end

    local function glyph(name, x, y, size, alpha, color)
        ass:new_event()
        local total_fade = M.mult_alpha(alpha or 0, cfade)
        if color then
            ass:append(string.format("{\\rDefault\\an5\\bord0\\shad0\\blur0\\1c&H%s&%s%s%s}",
                color, A(alpha), scale_tag, cut_tag))
        else
            -- Emit A(alpha) before \4a so \alpha does not reset shadow opacity to 0x00 (solid black).
            -- Keep \bord0 so the invisible ICON_FRAME alignment path is never stroked.
            ass:append(string.format("{\\rDefault\\an5\\bord0\\blur0\\1c&HFFFFFF&%s\\xshad0\\yshad1.0\\4c&H000000&\\4a&H%02X&%s%s}",
                A(alpha), M.mult_alpha(0x38, total_fade), scale_tag, cut_tag))
        end
        ass:pos(XC(x), Y(y))
        ass:append(icons_mod.icon_drawing(ctx, name, size))
    end

    m.header_reset_rect = nil
    local in_frame = g.in_frame
    if m.title then
        local hdr_h = g.header_h or CFG.header_h
        local cy = g.y + (g.compact_panel and (CFG.header_h / 2 + 5) or (CFG.header_h / 2 + 2))
        if in_frame then
            feedback(0, inner_x, g.y + 6, inner_w, hdr_h - 10, 10)
            glyph("menu_back", inner_x + 12, cy, 14, m.hover == 0 and 0x00 or 0x24)
            text(inner_x + 26, cy, 4, st.heading, CFG.title_fs, in_frame.item.label, 0)
        elseif m.back then
            feedback(0, inner_x, g.y + CFG.pad, inner_w, CFG.header_h - CFG.pad, row_r)
            glyph("menu_back", inner_x + 13, cy, 14, 0x30)
            text(inner_x + 26, cy, 4, st.heading, CFG.title_fs, m.title, 0)
        else
            if m.header and m.header.reset then
                local rx = g.x + g.w - 14 - 28
                local ry_btn = cy - 14
                m.header_reset_rect = { x1 = rx, y1 = ry_btn, x2 = rx + 28, y2 = ry_btn + 28 }
                if m.header.enabled then
                    if m.hover == 0 then
                        item_surface(rx, ry_btn, 28, 28, 8, "FFFFFF", m.pressed == 0 and 0xD4 or 0xE6)
                    end
                    glyph("v2_reset", rx + 14, cy, 14, m.hover == 0 and 0x00 or 0x20)
                else
                    glyph("v2_reset", rx + 14, cy, 14, 0xB4)
                end
            elseif m.header then
                feedback(0, inner_x, g.y + CFG.pad, inner_w, CFG.header_h - CFG.pad, row_r)
                local muted = M.osc_color_convert(user_opts.muted_text_color)
                local lx = inner_x + inner_w - 10
                glyph("menu_chevron", lx - 4, cy, 12, m.hover == 0 and 0 or 0x30, muted)
                text(lx - 16, cy, 6, st.meta, CFG.meta_fs, m.header.label, m.hover == 0 and 0 or 0x20)
            end
            text(g.x + (g.compact_panel and 14 or 16), cy, 4, st.heading, CFG.title_fs, m.title, 0)
        end
        if g.compact_panel then
            ass:new_event()
            ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                M.mult_alpha(0xE6, cfade), cut_tag))
            ass:pos(XC(g.x + 14), Y(g.y + hdr_h - 3))
            ass:draw_start()
            ass:rect_cw(0, 0, (g.w - 28) * k, math.max(0.5, theme.glass_edge_width(ctx)) * k)
            ass:draw_stop()
        end
        if m.solo then
            text(inner_x + inner_w - 12, cy, 6, st.heading, CFG.fs, m.items[1].meta, 0)
        end
    end

    local wanted = {}
    m.slider_bounds = {}
    m.stepper_bounds = {}
    m.control_boxes = {}
    local function add_ctrl_box(x, y, w, h, r, state_val)
        if w <= 2 or h <= 2 then return end
        m.control_boxes[#m.control_boxes + 1] = {
            x = x, y = y, w = w, h = h, r = r or (h / 2), state = state_val or 0,
        }
    end
    if m.title and g.top and g.y and g.top > g.y + 10 then
        local title_w = M.estimate_text_width(ctx, m.title, st.heading) + ((m.back or in_frame) and 34 or 14)
        add_ctrl_box(g.x + 10, g.y + 8, math.min(g.w - 20, title_w), math.max(20, g.top - g.y - 10), 10, 0)
    end

    -- When a selector is open, render its selectable/scrollable options inside the exact fixed frame
    if in_frame then
        local ex = in_frame
        local opts = ex.item.selector.options or {}
        local sc = m.expanded_scroll or 0
        for oi = 1, ex.vis do
            local opt_idx = sc + oi
            local opt = opts[opt_idx]
            if not opt then break end
            local oy = ex.y + (oi - 1) * ex.opt_h
            local ocy = oy + ex.opt_h / 2
            local row_w = ex.w - (ex.max_scroll > 0 and 6 or 0)
            local is_hov = (m.expanded_hover == opt_idx)
            if opt.active then
                if glass_look.contrast then
                    item_surface(ex.x, oy + 2, row_w, ex.opt_h - 4, 10, glass_look.selected_bgr, glass_look.selected_alpha)
                else
                    glass_capsule(ex.x, oy + 2, row_w, ex.opt_h - 4, 10, glass_look.selected_bgr, glass_look.selected_alpha, 0x64)
                end
            end
            if is_hov then
                item_surface(ex.x, oy + 2, row_w, ex.opt_h - 4, 10, "FFFFFF",
                    m.expanded_pressed == opt_idx and 0xD4 or 0xE6)
            end
            local opt_r = ex.x + row_w - 10
            if opt.active then
                glyph("menu_check", opt_r - 4, ocy, 13, 0, glass_look.contrast and glass_look.selected_ink_bgr or nil)
                opt_r = opt_r - 20
            elseif opt.submenu then
                glyph("menu_chevron", opt_r - 4, ocy, 12, 0x38)
                opt_r = opt_r - 18
            end
            local o_style = opt.active and st.selected or st.label
            local o_lbl = fit_label(ctx, opt, opt_r - (ex.x + 10), o_style .. "{\\fs" .. CFG.fs .. "}")
            text(ex.x + 10, ocy, 4, o_style, CFG.fs, o_lbl, 0,
                clip_rect(XC(ex.x + 8), Y(oy), XC(opt_r), Y(oy + ex.opt_h)))
            add_ctrl_box(ex.x + 2, oy + 4, row_w - 4, ex.opt_h - 8, 10, (is_hov or opt.active) and 1 or 0)
        end
        if ex.max_scroll > 0 then
            local tr_y, tr_h = ex.y + 4, ex.h - 8
            local th = math.max(18, tr_h * ex.vis / ex.total)
            local ty = tr_y + (tr_h - th) * sc / ex.max_scroll
            ass:new_event()
            ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                M.mult_alpha(0xA4, cfade), cut_tag))
            ass:pos(XC(ex.x + ex.w - 3), Y(ty))
            ass:draw_start()
            ass:round_rect_cw(0, 0, 3 * k, th * k, 1.5 * k)
            ass:draw_stop()
        end
        master_ass:new_event()
        master_ass:append(ass:text_of())
        return
    end

    local val_fs = g.compact_panel and CFG.fs or CFG.meta_fs

    for r, cell in ipairs(g.cells) do
        local i = m.scroll + r
        local item = m.items[i]
        if not item then break end
        local inner_x, inner_w = cell.x, cell.w
        local side_inset = g.compact_panel and 6 or 10
        local right = inner_x + inner_w - side_inset
        local ry = cell.y
        local row_h = m.row_h
        local cy = ry + row_h / 2

        if item.sep and not g.scrolls then
            ass:new_event()
            ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                M.mult_alpha(0xE2, cfade), cut_tag))
            ass:pos(XC(inner_x + side_inset), Y(ry - CFG.sep_h / 2 - 0.5))
            ass:draw_start()
            ass:rect_cw(0, 0, (inner_w - 2 * side_inset) * k, math.max(0.5, theme.glass_edge_width(ctx)) * k)
            ass:draw_stop()
        end

        local selected = item.active and not item.toggle and (not item.slider or item.theme_id)
        local label_style = selected and st.selected or st.label
        local selection_w = item.theme_id and math.min(m.theme_label_w, inner_w * 0.40 - 4) or cell.w
        if selected then
            if glass_look.contrast then
                item_surface(cell.x, ry + 2, selection_w, row_h - 4, 11, glass_look.selected_bgr, glass_look.selected_alpha)
            else
                glass_capsule(cell.x, ry + 2, selection_w, row_h - 4, 11, glass_look.selected_bgr, glass_look.selected_alpha, 0x64)
            end
        end
        local rail_focus = item.slider and m.keyboard and m.hover == i and (m.solo or m.rail_focus == i)
        if not rail_focus and not item.segmented then
            local name_focus = item.theme_id and m.keyboard and m.hover == i
            local fw = name_focus and selection_w or cell.w
            feedback(i, cell.x, ry + 2, fw, row_h - 4, 11, selected)
        elseif item.segmented and m.keyboard and m.hover == i then
            item_surface(cell.x, ry + 4, cell.w, row_h - 8, (row_h - 8) / 2, glass_look.focus_bgr, 0x12, true)
        end

        local edge = 0
        if g.scrolls and not m.covers and g.rows > 2 then
            if (m.scroll > 0 and r == 1) or (m.scroll + g.rows < #m.items and r == g.rows) then edge = 0x10 end
        end

        if item.slider and item.slider.inline then
            local sl = item.slider
            local content_l = inner_x + side_inset
            local icon_cx = content_l + 10
            local label_x = item.icon and (content_l + 30) or content_l
            local val_w = 34
            local dot_d = slider.dot_diameter
            local half_w = dot_d / 2
            local lbl_slot = m.inline_slider_lbl_w or 56
            local tx1 = label_x + lbl_slot + half_w
            local tx2 = right - val_w - 6 - half_w
            if tx2 < tx1 + 36 then tx1 = tx2 - 36 end
            local ratio = slider.fraction(sl, sl.value)
            local def_ratio = sl.default_val and slider.fraction(sl, sl.default_val)
            local tw = math.max(10, tx2 - tx1)
            local knob_cx = tx1 + tw * ratio
            local track_h = slider.track_height * k
            local base_fade = M.mult_alpha(edge, cfade)

            if item.icon then
                glyph(item.icon, icon_cx, cy, CFG.icon, edge)
            end
            local label = fit_label(ctx, item, math.max(32, tx1 - half_w - label_x - 4), st.label .. "{\\fs" .. CFG.fs .. "}")
            text(label_x, cy, 4, st.label, CFG.fs, label, edge,
                clip_rect(XC(label_x - 2), Y(ry), XC(tx1 - half_w - 2), Y(ry + row_h)))

            -- Volume-bar matching track (6px rail, accent fill, 10px white circular knob)
            ass:new_event()
            ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                M.mult_alpha(0x68, base_fade), cut_tag))
            ass:pos(XC(tx1), Y(cy - slider.track_height / 2))
            ass:draw_start()
            ass:round_rect_cw(0, 0, tw * k, track_h, track_h / 2)
            ass:draw_stop()

            if ratio > 0.005 then
                ass:new_event()
                ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&H%s&\\1a&H%02X&%s}",
                    accent_bgr, M.mult_alpha(0x00, base_fade), cut_tag))
                ass:pos(XC(tx1), Y(cy - slider.track_height / 2))
                ass:draw_start()
                ass:round_rect_cw(0, 0, math.max(4, tw * ratio) * k, track_h, track_h / 2)
                ass:draw_stop()
            end

            if def_ratio then
                ass:new_event()
                ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                    M.mult_alpha(0x88, base_fade), cut_tag))
                ass:pos(XC(tx1 + tw * def_ratio - 0.75), Y(cy - 3.5))
                ass:draw_start()
                ass:round_rect_cw(0, 0, 1.5 * k, 7 * k, 0.75 * k)
                ass:draw_stop()
            end

            -- Circular white dot knob matching volumebar
            ass:new_event()
            ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                M.mult_alpha(0x00, base_fade), cut_tag))
            ass:pos(XC(knob_cx - half_w), Y(cy - half_w))
            ass:draw_start()
            slider.thumb_path(ass, half_w * k, half_w * k, half_w * k, half_w * k)
            ass:draw_stop()

            if rail_focus then
                item_surface(knob_cx - half_w - 3, cy - half_w - 3, dot_d + 6, dot_d + 6, (dot_d + 6) / 2, glass_look.focus_bgr, 0, true)
            end
            if item.meta then
                text(right, cy, 6, st.meta, val_fs, item.meta, edge)
            end
            m.slider_bounds[i] = {
                x1 = XC(tx1), x2 = XC(tx2), y1 = Y(ry), y2 = Y(ry + row_h),
                cy = Y(cy), half_w = half_w * k, half_h = 12 * k,
            }
            add_ctrl_box(cell.x + 2, ry + 4, cell.w - 4, row_h - 8, 10, m.hover == i and 1 or 0)
        elseif item.slider then
            local sl = item.slider
            local dot = sl.property == "volume"
            local half_w = (dot and slider.dot_diameter or slider.thumb_width) / 2
            local h = dot and slider.dot_diameter or slider.thumb_height
            local tx1, tx2 = inner_x + half_w + 1, right - half_w
            local ty = ry + row_h - 14
            if item.theme_id then
                local read_w = math.max(34, M.estimate_text_width(ctx, "100%", st.value .. "{\\fs" .. CFG.meta_fs .. "}"))
                tx1 = inner_x + selection_w + 4 + half_w
                tx2 = right - read_w - 8 - half_w
                tx1 = math.min(tx1, tx2 - 36)
                ty = cy
            elseif m.solo then
                ty = ry + 14
            end
            local ratio = slider.fraction(sl, sl.value)
            local def_ratio = sl.default_val and slider.fraction(sl, sl.default_val)
            local tw = tx2 - tx1
            local knob_cx = tx1 + tw * ratio
            local track_h = slider.track_height * k
            local base_fade = M.mult_alpha(edge, cfade)

            if item.theme_id then
                local label_x = inner_x + 12
                local label = fit_label(ctx, item, math.min(tx1 - label_x - half_w - 6, selection_w - 20), label_style .. "{\\fs" .. CFG.fs .. "}")
                text(label_x, cy, 4, label_style, CFG.fs, label, edge)
                text(right, cy, 6, st.value, CFG.meta_fs, item.meta, edge)
            elseif not m.solo then
                local hdr_label = fit_label(ctx, item, math.max(60, tw - 48), st.label .. "{\\fs" .. CFG.fs .. "}")
                text(tx1, ry + 13, 4, st.label, CFG.fs, hdr_label, edge,
                    clip_rect(XC(tx1 - 2), Y(ry), XC(tx2 - 44), Y(ry + 24)))
                if item.meta then text(tx2, ry + 13, 6, st.value, CFG.meta_fs, item.meta, edge) end
            end

            ass:new_event()
            ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                M.mult_alpha(0x68, base_fade), cut_tag))
            ass:pos(XC(tx1), Y(ty - slider.track_height / 2))
            ass:draw_start()
            ass:round_rect_cw(0, 0, tw * k, track_h, track_h / 2)
            ass:draw_stop()

            if ratio > 0.005 then
                ass:new_event()
                ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&H%s&\\1a&H%02X&%s}",
                    accent_bgr, M.mult_alpha(0x00, base_fade), cut_tag))
                ass:pos(XC(tx1), Y(ty - slider.track_height / 2))
                ass:draw_start()
                ass:round_rect_cw(0, 0, math.max(4, tw * ratio) * k, track_h, track_h / 2)
                ass:draw_stop()
            end

            if m.solo then
                local marks = sl.stops or {sl.min, sl.default_val or sl.min, sl.max}
                local previous
                for j, value in ipairs(marks) do
                    local at = tx1 + tw * slider.fraction(sl, value)
                    local reference = value == sl.default_val
                    if value ~= previous then
                        item_surface(at - 1, ty + 9, 2, reference and 5 or 2, 1, "FFFFFF", reference and 0x10 or 0x46)
                        if j == 1 or j == #marks or (reference and at > tx1 + 46 and at < tx2 - 46) then
                            local an = value == sl.min and 4 or value == sl.max and 6 or 5
                            text(at, ry + row_h - 12, an, st.tick, CFG.meta_fs, sl.format(value), 0x08)
                        end
                    end
                    previous = value
                end
            elseif def_ratio then
                ass:new_event()
                ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                    M.mult_alpha(0x88, base_fade), cut_tag))
                ass:pos(XC(tx1 + tw * def_ratio - 1), Y(ty - 4))
                ass:draw_start()
                ass:round_rect_cw(0, 0, 2 * k, 8 * k, k)
                ass:draw_stop()
            end

            ass:new_event()
            ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                M.mult_alpha(dot and 0 or 0x06, base_fade), cut_tag))
            ass:pos(XC(knob_cx - half_w), Y(ty - h / 2))
            ass:draw_start()
            slider.thumb_path(ass, half_w * k, h / 2 * k, half_w * k, h / 2 * k)
            ass:draw_stop()

            if not dot then
                item_surface(knob_cx - half_w + 1, ty - h / 2 + 1, 2 * half_w - 2, h - 2, h / 2 - 1, "ECE9E7", edge)
            end
            if rail_focus then
                item_surface(knob_cx - half_w - 4, ty - h / 2 - 4, 2 * half_w + 8, h + 8, h / 2 + 4, glass_look.focus_bgr, 0, true)
            end
            m.slider_bounds[i] = {x1 = XC(tx1), x2 = XC(tx2), y1 = Y(ry), y2 = Y(ry + row_h),
                cy = Y(ty), half_w = half_w * k, half_h = h / 2 * k}
            if m.solo then
                add_ctrl_box(cell.x + 4, ry + 6, cell.w - 8, row_h - 10, 10, 0)
            else
                add_ctrl_box(cell.x + 2, ry + 2, cell.w - 4, row_h - 4, 10, m.hover == i and 1 or 0)
            end
        elseif item.segmented then
            local seg = item.segmented
            local sx = cell.x
            local sy = ry + 4
            local sw = cell.w
            local sh = row_h - 8
            local sr = sh / 2
            local opts = seg.options
            if not opts or #opts < 2 then
                opts = {
                    { id = seg.left_id or "liquid-glass", label = seg.left_label or "Liquid" },
                    { id = seg.right_id or "frosted-dark", label = seg.right_label or "Frosted" },
                }
            end
            local n = #opts
            local active_idx = seg.active_index or (seg.active_side == "right" and 2 or 1)
            active_idx = math.max(1, math.min(n, active_idx))
            local seg_w = (sw - 4) / n

            local pos = active_idx - 1
            local anim = ms.switch_anim["theme_seg"]
            if anim then
                if not glass_look.motion then
                    ms.switch_anim["theme_seg"] = nil
                else
                    local p = (ctx.mp.get_time() - anim.t0) / 0.18
                    if p >= 1 then
                        ms.switch_anim["theme_seg"] = nil
                    else
                        pos = anim.from + (anim.to - anim.from) * M.ease_out(p)
                        if ctx.events then ctx.events.request_tick() end
                    end
                end
            end
            local active_x = sx + 2 + seg_w * pos

            -- Multi-layer translucent glass trough + floating crystal glass pill thumb
            if glass_look.contrast then
                item_surface(sx, sy, sw, sh, sr, "FFFFFF", M.mult_alpha(0xD8, edge))
                item_surface(active_x, sy + 2, seg_w, sh - 4, math.max(4, sr - 2), glass_look.selected_bgr, M.mult_alpha(0x00, edge))
            else
                glass_capsule(sx, sy, sw, sh, sr, "08090C", M.mult_alpha(0xA4, edge), M.mult_alpha(0xA0, edge), 0.75)
                glass_capsule(active_x, sy + 2, seg_w, sh - 4, math.max(4, sr - 2), "FFFFFF", M.mult_alpha(0xCC, edge), M.mult_alpha(0x20, edge), 1.0)
            end

            local seg_fs = 15
            for oi = 1, n do
                local is_act = (oi == active_idx)
                local o_style = is_act and st.selected or st.label
                local o_fade = is_act and edge or M.mult_alpha(0x14, edge)
                text(sx + 2 + seg_w * (oi - 0.5), cy, 5, o_style, seg_fs, opts[oi].label, o_fade)
            end
            add_ctrl_box(sx, sy, sw, sh, sr, m.hover == i and 1 or 0)
        else
            local icon_x = inner_x
            local content_l = inner_x + side_inset
            local label_x
            if m.covers then
                label_x = icon_x + CFG.COVER_X + CFG.COVER_W + CFG.COVER_GAP
            elseif g.compact_panel and m.icons then
                label_x = content_l + 30
            else
                label_x = icon_x + (m.icons and 38 or 12)
            end
            local trail = right

            if item.cover then
                local tx, ty = icon_x + CFG.COVER_X, cy - CFG.COVER_H / 2
                ass:new_event()
                ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                    M.mult_alpha(0xE0, cfade), cut_tag))
                ass:pos(XC(tx - 1), Y(ty - 1))
                ass:draw_start()
                ass:round_rect_cw(0, 0, (CFG.COVER_W + 2) * k, (CFG.COVER_H + 2) * k, (CFG.COVER_R + 1) * k)
                ass:draw_stop()

                local file = ms.cover_files[item.cover]
                if file == nil and not ms.cover_asked[item.cover] then
                    ms.cover_asked[item.cover] = true
                    wanted[#wanted + 1] = item.cover
                end
                local still = not m.closing and mo.slide == 0 and math.abs(k - 1) < 0.003 and cfade < 8
                    and (not m.from or mo.done)
                if file and still and edge < 0x80 and r <= CFG.COVER_SLOTS then
                    ms.cover_want[CFG.COVER_SLOT0 + r - 1] = { file = file, x = XC(tx), y = Y(ty) }
                end
            end

            if item.icon then
                local icx = m.covers and (icon_x + CFG.COVER_X + CFG.COVER_W / 2)
                    or (g.compact_panel and (content_l + 10) or (icon_x + 18))
                glyph(item.icon, icx, cy, CFG.icon, edge, selected and glass_look.selected_ink_bgr)
            end

            if item.stepper then
                local stp = item.stepper
                local sw, sh = 88, 30
                local sx, sy = right - sw, cy - sh / 2
                local active_step = (m.hover == i) or (m.dragging_stepper and m.dragging_stepper.row == i)
                m.stepper_bounds[i] = { x1 = sx, y1 = sy, x2 = sx + sw, y2 = sy + sh, dec_x2 = sx + 26, inc_x1 = sx + sw - 26 }
                if active_step then
                    local pill_a = (m.dragging_stepper and m.dragging_stepper.row == i) and 0xD4 or 0xE6
                    item_surface(sx, sy, sw, sh, 9, "FFFFFF", pill_a)
                    local at_min = stp.value <= stp.min + 1e-6
                    local at_max = stp.value >= stp.max - 1e-6
                    glyph("v2_chev_l", sx + 11, cy, 11, at_min and 0xA8 or 0x18)
                    glyph("v2_chev_r", sx + sw - 11, cy, 11, at_max and 0xA8 or 0x18)
                end
                if item.meta then
                    text(sx + sw / 2, cy, 5, active_step and st.label or st.meta, val_fs, item.meta, edge)
                end
                local label_right = sx - 8
                local label = fit_label(ctx, item, label_right - label_x, label_style .. "{\\fs" .. CFG.fs .. "}")
                text(label_x, cy, 4, label_style, CFG.fs, label, edge,
                    clip_rect(XC(label_x - 2), Y(ry), XC(label_right), Y(ry + row_h)))
                add_ctrl_box(cell.x + 2, ry + 4, cell.w - 4, row_h - 8, 10, active_step and 1 or 0)
            else
                if item.toggle then
                    local pos = item.active and 1 or 0
                    local anim = item.switch_key and ms.switch_anim[item.switch_key]
                    if anim then
                        if not glass_look.motion then
                            ms.switch_anim[item.switch_key] = nil
                        else
                            local p = (ctx.mp.get_time() - anim.t0) / 0.18
                            if p >= 1 then
                                ms.switch_anim[item.switch_key] = nil
                            else
                                pos = anim.from + (anim.to - anim.from) * M.ease_out(p)
                                if ctx.events then ctx.events.request_tick() end
                            end
                        end
                    end

                    local sw_w, sw_h, sw_r = 36, 20, 10
                    local sw_x, sw_y = right - sw_w, cy - sw_h / 2
                    local base_fade = M.mult_alpha(edge, cfade)
                    local rim_w = math.max(0.65, theme.glass_edge_width(ctx)) * k

                    ass:new_event()
                    ass:append(string.format("{\\rDefault\\an7\\bord%g\\shad0\\blur0\\1c&H%s&\\1a&H%02X&\\3c&HFFFFFF&\\3a&H%02X&%s}",
                        rim_w, glass_look.contrast and "FFFFFF" or "08090C",
                        M.mult_alpha(glass_look.contrast and 0xB8 or 0x92, base_fade),
                        M.mult_alpha(glass_look.contrast and 0x86 or 0x7A, base_fade), cut_tag))
                    ass:pos(XC(sw_x), Y(sw_y))
                    ass:draw_start()
                    ass:round_rect_cw(0, 0, sw_w * k, sw_h * k, sw_r * k)
                    ass:draw_stop()

                    if pos > 0.01 then
                        local on_fill_target = glass_look.contrast and 0x10 or 0x26
                        local on_fill = math.floor(255 - (255 - on_fill_target) * pos + 0.5)
                        local on_rim = math.floor(255 - (255 - 0x7A) * pos + 0.5)
                        ass:new_event()
                        ass:append(string.format("{\\rDefault\\an7\\bord%g\\shad0\\blur0\\1c&H%s&\\1a&H%02X&\\3c&HFFF2E0&\\3a&H%02X&%s}",
                            rim_w, accent_bgr, M.mult_alpha(on_fill, base_fade), M.mult_alpha(on_rim, base_fade), cut_tag))
                        ass:pos(XC(sw_x), Y(sw_y))
                        ass:draw_start()
                        ass:round_rect_cw(0, 0, sw_w * k, sw_h * k, sw_r * k)
                        ass:draw_stop()
                    end

                    local knob_d, knob_r, knob_pad = 16, 8, 2
                    local knob_x = sw_x + knob_pad + (sw_w - 2 * knob_pad - knob_d) * pos
                    local knob_y = sw_y + knob_pad

                    ass:new_event()
                    ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur2\\1c&H000000&\\1a&H%02X&%s}",
                        M.mult_alpha(0xB8, base_fade), cut_tag))
                    ass:pos(XC(knob_x), Y(knob_y + 1))
                    ass:draw_start()
                    ass:round_rect_cw(0, 0, knob_d * k, knob_d * k, knob_r * k)
                    ass:draw_stop()

                    local knob_alpha = glass_look.contrast
                        and math.floor(0x1E - (0x1E - 0x04) * pos + 0.5)
                        or math.floor(0x64 - (0x64 - 0x38) * pos + 0.5)
                    local knob_rim_a = glass_look.contrast and 0xFF or math.floor(0x28 - (0x28 - 0x0C) * pos + 0.5)
                    local knob_rim_w = glass_look.contrast and 0 or (math.max(0.8, theme.glass_edge_width(ctx)) * k)
                    ass:new_event()
                    ass:append(string.format("{\\rDefault\\an7\\bord%g\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&\\3c&HFFFFFF&\\3a&H%02X&%s}",
                        knob_rim_w, M.mult_alpha(knob_alpha, base_fade), M.mult_alpha(knob_rim_a, base_fade), cut_tag))
                    ass:pos(XC(knob_x), Y(knob_y))
                    ass:draw_start()
                    ass:round_rect_cw(0, 0, knob_d * k, knob_d * k, knob_r * k)
                    ass:draw_stop()

                    trail = sw_x - 10
                end

                if item.on_delete then
                    local del_x1 = right - 24
                    local del_cx = right - 10
                    if m.hover_del == i then
                        ass:new_event()
                        ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
                            M.mult_alpha(m.pressed_del == i and 0xBA or 0xD2, cfade), cut_tag))
                        ass:pos(XC(del_x1), Y(ry + 3))
                        ass:draw_start()
                        ass:round_rect_cw(0, 0, 28 * k, (row_h - 6) * k, 8 * k)
                        ass:draw_stop()
                    end
                    glyph("menu_delete", del_cx, cy, 15, m.hover_del == i and edge or M.mult_alpha(0x55, edge), selected and glass_look.selected_ink_bgr)
                    trail = del_x1 - 10
                end

                if item.selector then
                    local exp_open = (m.expanded_id == item.selector.id)
                    glyph("v2_chevron_ud", right - 5, cy, 12, (exp_open or m.hover == i) and 0x00 or M.mult_alpha(0x24, edge))
                    trail = right - 16
                elseif item.submenu then
                    glyph("menu_chevron", right - 4, cy, 12, M.mult_alpha(0x50, edge), selected and glass_look.selected_ink_bgr or M.osc_color_convert(user_opts.muted_text_color))
                    trail = right - 16
                end

                local meta_style = selected and st.selected or st.meta
                local meta_w = item.meta and M.estimate_text_width(ctx, item.meta, meta_style .. "{\\fs" .. val_fs .. "}") or 0
                if item.meta then text(trail, cy, 6, meta_style, val_fs, item.meta, edge) end
                local label_right = trail - (item.meta and meta_w + 12 or 0)
                local label = fit_label(ctx, item, label_right - label_x, label_style .. "{\\fs" .. CFG.fs .. "}")
                text(label_x, cy, 4, label_style, CFG.fs, label, edge,
                    clip_rect(XC(label_x - 2), Y(ry), XC(label_right), Y(ry + row_h)))

                -- Compact shared rounded pill for icon + label text only (leaving gaps & empty space crystal clear)
                local drawn_w = math.min(label_right - label_x, M.estimate_text_width(ctx, label, label_style .. "{\\fs" .. CFG.fs .. "}"))
                local bx1 = item.icon and (icon_x + 4) or (label_x - 6)
                local bx2 = math.min(right - 2, label_x + drawn_w + 8)
                local st_val = (m.pressed == i and 2) or ((m.hover == i or selected) and 1) or 0
                add_ctrl_box(bx1, ry + 5, bx2 - bx1, row_h - 10, (row_h - 10) * 0.45, st_val)
                if item.meta and meta_w > 2 and not item.toggle then
                    add_ctrl_box(trail - meta_w - 6, ry + 6, meta_w + 12, row_h - 12, (row_h - 12) * 0.45, st_val)
                end
            end
        end
    end

    if #wanted > 0 then
        ctx.mp.commandv("script-message-to", "thumbz", "covers", ctx.utils.format_json(wanted))
    end

    if g.scrolls then
        local track_y, track_h = g.top + 4, g.cells[#g.cells].y - g.top + m.row_h - 8
        local thumb_h = math.max(18, track_h * g.rows / math.ceil(#m.items / g.columns))
        local thumb_y = track_y + (track_h - thumb_h) * m.scroll / g.max_scroll
        ass:new_event()
        ass:append(string.format("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&HFFFFFF&\\1a&H%02X&%s}",
            M.mult_alpha(0xA8, cfade), cut_tag))
        ass:pos(X(g.x + g.w - 9), Y(thumb_y))
        ass:draw_start()
        ass:round_rect_cw(0, 0, 3 * k, thumb_h * k, 1.5 * k)
        ass:draw_stop()
    end

    -- Optional hover tooltip above compact menu (1.0s hover dwell delay)
    local MENU_TIP_DELAY = 1.0
    if not m.closing and not m.dragging_slider and not m.dragging_stepper then
        local tip, is_reset_tip, tip_key = nil, false, nil
        if m.hover == 0 and m.header and m.header.reset and m.header.enabled and m.header.tooltip then
            tip, is_reset_tip, tip_key = m.header.tooltip, true, "reset"
        elseif m.hover and m.hover > 0 and m.items[m.hover] and m.items[m.hover].tooltip then
            tip, tip_key = m.items[m.hover].tooltip, "row_" .. tostring(m.hover)
        end
        if tip and tip ~= "" then
            local now = ctx.mp.get_time()
            if m.tip_key ~= tip_key then
                m.tip_key = tip_key
                m.tip_t0 = now
                if m.tip_timer then m.tip_timer:kill(); m.tip_timer = nil end
                m.tip_timer = ctx.mp.add_timeout(MENU_TIP_DELAY + 0.02, function()
                    m.tip_timer = nil
                    if ctx.events then ctx.events.request_tick() end
                end)
            end
            if (now - (m.tip_t0 or now)) >= MENU_TIP_DELAY then
                local tip_fs = is_reset_tip and CFG.title_fs or (user_opts.tooltip_font_size or 13)
                local tip_style = is_reset_tip and st.heading or st.meta
                local tip_w = M.estimate_text_width(ctx, tip, tip_style .. "{\\fs" .. tip_fs .. "}") + 22
                local tip_h = tip_fs + 14
                local anchor_cx = (is_reset_tip and m.header_reset_rect)
                    and ((m.header_reset_rect.x1 + m.header_reset_rect.x2) / 2)
                    or (g.x + g.w / 2)
                local tx = math.max(12, math.min(ctx.osc_param.playresx - 12 - tip_w, anchor_cx - tip_w / 2))
                local ty = math.max(8, g.y - tip_h - 8)
                item_surface(tx, ty, tip_w, tip_h, 9, "0A0B0F", 0x38)
                text(tx + tip_w / 2, ty + tip_h / 2, 5, tip_style, tip_fs, tip, 0)
            end
        elseif m.tip_key then
            m.tip_key, m.tip_t0 = nil, nil
            if m.tip_timer then m.tip_timer:kill(); m.tip_timer = nil end
        end
    elseif m.tip_key then
        m.tip_key, m.tip_t0 = nil, nil
        if m.tip_timer then m.tip_timer:kill(); m.tip_timer = nil end
    end

    master_ass:new_event()
    master_ass:append(ass:text_of())
end

function renderer.menu_covers_sync(ctx)
    local ms = ctx.menu_state
    local CFG = ctx.menu_prov.CFG
    local d = ctx.state.osd_dimensions or {}
    local sx, sy = (d.w or 0) / ctx.osc_param.playresx, (d.h or 0) / ctx.osc_param.playresy

    for id = CFG.COVER_SLOT0, CFG.COVER_SLOT0 + CFG.COVER_SLOTS - 1 do
        local want, shown = ms.cover_want[id], ms.cover_shown[id]
        if want and sx > 0 then
            local x, y = math.floor(want.x * sx + 0.5), math.floor(want.y * sy + 0.5)
            local w, h = math.floor(CFG.COVER_W * sx + 0.5), math.floor(CFG.COVER_H * sy + 0.5)
            if not shown or shown.file ~= want.file or shown.x ~= x or shown.y ~= y or shown.w ~= w or shown.h ~= h then
                ctx.mp.command_native_async({
                    "overlay-add", id, x, y, want.file, 0, "bgra", 160, 90, 640, w, h,
                }, function() end)
                ms.cover_shown[id] = { file = want.file, x = x, y = y, w = w, h = h }
            end
        elseif shown then
            ctx.mp.command_native_async({ "overlay-remove", id }, function() end)
            ms.cover_shown[id] = nil
        end
    end
    ms.cover_want = {}
end

return renderer
