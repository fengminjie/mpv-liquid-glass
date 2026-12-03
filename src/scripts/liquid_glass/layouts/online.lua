-- Online URL input card layout.
return function(ctx)
    local osc_param = ctx.osc_param
    local state = ctx.state
    local elements = ctx.elements
    local osc_styles = ctx.osc_styles
    local elem_mod = ctx.elem_mod
    local surface = ctx.surface
    local M = ctx.math

    local W, H = osc_param.playresx, osc_param.playresy
    local w, h = math.min(500, W - 32), math.min(116, H - 24)
    local x = math.floor((W - w) / 2)
    local y = state.home_visible and math.max(12, (H - h) / 2) or math.max(12, H - h - 24)

    state.glass_ui = true
    state.home_logo = nil
    state.panel_rect = { x1 = x, y1 = y, x2 = x + w, y2 = y + h, r = 24 }
    osc_param.areas = {}
    M.add_area(ctx, "input", x, y, x + w, y + h)
    M.add_area(ctx, "showhide", x - 8, y - 8, x + w + 8, y + h + 8)

    surface.glass_panel(ctx, "online", x, y, w, h, 24, "bottom")

    local function item(name, cx, cy, bw, bh, style)
        local l = elem_mod.add_layout(ctx, name)
        l.geometry = { x = cx, y = cy, an = 5, w = bw, h = bh }
        l.style = style or osc_styles.glass_text
        elements[name].hover_radius, elements[name].hover_pad = 10, 0
    end

    local header_y = y + 27
    item("online_back", x + 26, header_y, 32, 32, osc_styles.glass_icon)
    item("online_title", x + 48, header_y, math.max(80, w - 110), 28, osc_styles.glass_heading)
    elements["online_title"].layout.geometry.an = 4
    if state.online_focus == "back" then
        elements["online_back"].layout.style = osc_styles.glass_icon .. "{\\1c&HFFCC66&}"
    end

    local btn_size, gap = 40, 12
    local field_x = x + 18
    local field_w = w - 36 - gap - btn_size
    local field_h = 40
    local row_cy = y + h - 36
    local field_y = row_cy - field_h / 2

    local l = elem_mod.add_layout(ctx, "online_field_bg")
    l.geometry = { x = field_x, y = field_y, an = 7, w = field_w, h = field_h }
    l.style = "{\\1c&HFFFFFF&}"
    l.alpha[1], l.box.radius, l.layer = 0xE2, 12, 46

    local pad_x = 16
    item("online_text", field_x + pad_x, row_cy, field_w - pad_x * 2, field_h, osc_styles.glass_text ..
        string.format("{\\clip(%f,%f,%f,%f)}", field_x + pad_x, field_y + 2, field_x + field_w - pad_x, field_y + field_h - 2))
    elements["online_text"].layout.geometry.an = 4
    elements["online_text"].hover_radius = 12
    elements["online_text"].hover_pad = 0

    local play_cx = x + w - 18 - btn_size / 2
    local play_bg = elem_mod.add_layout(ctx, "online_play_bg")
    play_bg.geometry = { x = play_cx, y = row_cy, an = 5, w = btn_size, h = btn_size }
    play_bg.style = "{\\1c&H" .. ctx.glass_look.primary_btn_bgr .. "&}"
    play_bg.alpha[1], play_bg.box.radius, play_bg.layer = 0x10, btn_size / 2, 46
    item("online_play", play_cx, row_cy, btn_size, btn_size, osc_styles.glass_play .. "{\\1c&H29211A&\\fs20\\bord0\\shad0}")
    elements["online_play"].hover_radius = btn_size / 2
    elements["online_play"].hover_pad = 0
    elements["online_play"].hover_color = "#1A2129"
    elements["online_play"].hover_alpha = 0xE4
    elements["online_play"].layout.button.hoverstyle = "{}"
end
