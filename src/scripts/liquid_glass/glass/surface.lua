-- Liquid Glass ASS vector surface renderer, batched assdraw builder, and tooltips.
local surface = {}

local assdraw = require("mp.assdraw")

local batch_mt = {}
batch_mt.__index = batch_mt

function batch_mt.new_event(b)
    local a = assdraw.ass_new()
    b.n = b.n + 1
    b.list[b.n] = a
    b.cur = a
end

for _, name in ipairs({
    "append", "pos", "an", "draw_start", "draw_stop", "coord", "move_to", "line_to",
    "bezier_curve", "rect_cw", "rect_ccw", "round_rect_cw", "round_rect_ccw", "merge",
}) do
    batch_mt[name] = function(b, ...)
        if not b.cur then batch_mt.new_event(b) end
        return b.cur[name](b.cur, ...)
    end
end

function batch_mt.text_of(b)
    local t = {}
    for i = 1, b.n do t[i] = b.list[i].text end
    return table.concat(t, "\n")
end

function surface.batch_new()
    return setmetatable({ n = 0, list = {} }, batch_mt)
end

function surface.glass_rect(ctx, ass, x, y, w, h, r, opts)
    opts = opts or {}
    local M = ctx.math
    local theme = ctx.theme
    local glass_look = ctx.glass_look
    local user_opts = ctx.user_opts
    local fade = opts.fade or 0
    local outside = opts.outside or ""

    local function event(style)
        ass:new_event()
        ass:append(string.format("{\\rDefault\\an7\\pos(%f,%f)\\bord0\\shad0%s%s}", x, y, style, outside))
        ass:draw_start()
    end

    if opts.shadow ~= false and user_opts.glass_shadow then
        event(string.format("\\blur%g\\1c&H000000&\\1a&H%X&",
            opts.shadow_blur or 10, M.mult_alpha(opts.shadow_alpha or 0xBC, fade)))
        ass:round_rect_cw(0, opts.shadow_y or 3, w, h + (opts.shadow_y or 3), r)
        ass:draw_stop()
    end

    event(string.format("\\blur0\\1c&H%s&\\1a&H%X&",
        M.osc_color_convert(opts.color or glass_look.color),
        M.mult_alpha(opts.fill_alpha or M.opacity_alpha(glass_look.opacity), fade)))
    ass:round_rect_cw(0, 0, w, h, r)
    ass:draw_stop()

    local edge = opts.edge_alpha or M.opacity_alpha(glass_look.edge)
    if edge < 255 then
        local e = theme.glass_edge_width(ctx)
        event(string.format("\\blur0\\1c&HFFFFFF&\\1a&H%X&", M.mult_alpha(edge, fade)))
        ass:round_rect_cw(0, 0, w, h, r)
        ass:round_rect_ccw(e, e, w - e, h - e, math.max(0, r - e))
        ass:draw_stop()

        if opts.rim ~= false and glass_look.refraction and not glass_look.contrast and not theme.glass_lit(ctx) then
            local cut = math.min(r, h / 2)
            for _, band in ipairs({ { y - 2, y + cut * 0.5, 0x8C }, { y + cut * 0.5, y + cut, 0xC4 } }) do
                event(string.format("\\blur0.5\\1c&HFFFFFF&\\1a&H%X&\\clip(%f,%f,%f,%f)",
                    M.mult_alpha(band[3], fade), x - 2, band[1], x + w + 2, band[2]))
                ass:round_rect_cw(0, 0, w, h, r)
                ass:round_rect_ccw(e, e, w - e, h - e, math.max(0, r - e))
                ass:draw_stop()
            end
        end
    end
end

function surface.glass_panel(ctx, name, x, y, w, h, r, group)
    local elem_mod = ctx.elem_mod
    local theme = ctx.theme
    local shader = ctx.shader
    local M = ctx.math
    local glass_look = ctx.glass_look
    local user_opts = ctx.user_opts
    local lo

    local function part(suffix, layer)
        elem_mod.new_element(ctx, name .. suffix, "box")
        lo = elem_mod.add_layout(ctx, name .. suffix)
        lo.geometry = { x = x, y = y, an = 7, w = w, h = h }
        lo.layer = layer
        lo.group = group
        lo.box.radius = r
        return lo
    end

    local in_vid, left, top, right, bottom = shader.in_video(ctx, x, y, x + w, y + h, glass_look.refraction)
    local shader_surface = shader.active(ctx) and in_vid
    local partial = shader_surface and left ~= nil
    local outside = partial and string.format("\\iclip(%.3f,%.3f,%.3f,%.3f)", left, top, right, bottom) or ""
    local backing = not shader_surface or partial

    if user_opts.glass_shadow and backing then
        lo = part("_shadow", 7)
        lo.geometry.y = y + 6
        lo.style = "{\\blur20\\bord0\\shad0\\1c&H000000&" .. outside .. "}"
        lo.alpha[1] = 0xB8
    end

    lo = part("_bg", 8)
    lo.style = "{\\blur0\\bord0\\shad0\\1c&H" .. M.osc_color_convert(glass_look.color) .. "&" .. outside .. "}"
    lo.alpha[1] = backing and theme.glass_fill_alpha(ctx, (name == "panel" or partial) and 78 or nil)
        or theme.shader_fill_alpha(ctx, false)

    local edge = theme.glass_edge_width(ctx)
    lo = part("_edge", 9)
    lo.style = "{\\blur0\\bord0\\shad0\\1c&HFFFFFF&" .. outside .. "}"
    lo.box.ring = edge
    lo.alpha[1] = (not backing and theme.glass_lit(ctx)) and 0xFF or M.opacity_alpha(glass_look.edge)

    if name ~= "panel" and glass_look.refraction and not shader_surface then
        local cut = math.min(r, h / 2)
        lo = part("_rim", 9)
        lo.style = string.format("{\\blur0.5\\bord0\\shad0\\1c&HFFFFFF&\\clip(%f,%f,%f,%f)}", x - 2, y - 2, x + w + 2, y + cut * 0.5)
        lo.box.ring = edge
        lo.alpha[1] = 0x8C
        lo = part("_rim2", 9)
        lo.style = string.format("{\\blur0.5\\bord0\\shad0\\1c&HFFFFFF&\\clip(%f,%f,%f,%f)}", x - 2, y + cut * 0.5, x + w + 2, y + cut)
        lo.box.ring = edge
        lo.alpha[1] = 0xC4
    end
end

function surface.rrect_clip(x, y, w, h, r)
    local a = assdraw.ass_new()
    a:round_rect_cw(x, y, x + w, y + h, r)
    return string.format("\\clip(%d,%s)", a.scale, a.text)
end

function surface.draw_tooltip(ctx, ass, tx, ty, width, style, label, alpha)
    local M = ctx.math
    local fs = ctx.user_opts.tooltip_font_size
    local ph, pv = 8, 4
    local box_h = fs + 2 * pv
    local min_w = box_h + 2 * ph
    local box_w = math.max(width + 2 * ph, min_w)

    surface.glass_rect(ctx, ass, tx - box_w / 2, ty - fs - pv, box_w, box_h, box_h / 2, {
        fill_alpha = M.opacity_alpha(math.max(ctx.glass_look.opacity, 80)),
        shadow_blur = 8,
        shadow_y = 3,
        shadow_alpha = 0xC4,
    })

    ass:new_event()
    ass:append("{\\rDefault}")
    ass:pos(tx, ty)
    ass:an(2)
    ass:append(style)
    ass:append("{\\bord0\\shad0}")
    if alpha then M.ass_append_alpha(ctx, ass, alpha, 0) end
    ass:append(label)
end

function surface.ass_draw_cir_cw(ass, x, y, r)
    ass:round_rect_cw(x - r, y - r, x + r, y + r, r)
end

function surface.ass_draw_rr_h_cw(ass, x0, y0, x1, y1, r1, hexagon, r2)
    if hexagon then
        ass:hexagon_cw(x0, y0, x1, y1, r1, r2)
    else
        ass:round_rect_cw(x0, y0, x1, y1, r1, r2)
    end
end

return surface
