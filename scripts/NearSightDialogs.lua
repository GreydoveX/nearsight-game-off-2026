-- 航海卡片弹窗：与场景共用海水色、暖纸色和赭红强调色。
local UI = require("urhox-libs/UI")
local Style = require("NearSightStyle")
local C = Style.colors
local D = {}
-- 清透简洁：无题头色块，半透明暖纸正文，信息行用细竖线代替面板。
local PAPER = {247, 249, 241, 226}
local TEAL = {38, 83, 88, 255}
local BORDER = {179, 203, 192, 120}
local WHITE = {244, 250, 238, 255}

local Dialog = UI.Modal:Extend("NearSightVoyageDialog")
function Dialog:RenderModalContent(vg)
    local w, h = UI.GetWidth(), UI.GetHeight()
    self.size_ = w < 352 and "fullscreen" or w < 520 and "sm" or "md"
    -- 标题和操作按钮始终可见；小屏只滚动正文。
    if self.voyageScroll then
        local height = math.max(64, math.min(self.voyageBodyHeight, h - 192))
        if self.voyageScrollHeight ~= height then
            self.voyageScrollHeight = height
            self.voyageScroll:SetStyle {height = height}
        end
    end
    UI.Modal.RenderModalContent(self, vg)
end

function Dialog:RenderHeader(vg, x, y, width, title, close, alpha)
    local contentY = UI.Modal.RenderHeader(self, vg, x, y, width, title, close, alpha)
    -- 卡片右上角的小船和双层水纹，只是装饰，不参与命中。
    nvgSave(vg)
    nvgStrokeColor(vg, nvgRGBA(140, 180, 172, math.floor(alpha * 120)))
    nvgStrokeWidth(vg, 1.2)
    local cx = x + width - 52
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - 17, y + 35)
    nvgLineTo(vg, cx - 10, y + 42)
    nvgLineTo(vg, cx + 12, y + 42)
    nvgLineTo(vg, cx + 18, y + 35)
    nvgClosePath(vg)
    nvgMoveTo(vg, cx, y + 15)
    nvgLineTo(vg, cx, y + 34)
    nvgMoveTo(vg, cx + 3, y + 17)
    nvgLineTo(vg, cx + 14, y + 29)
    nvgLineTo(vg, cx + 3, y + 29)
    nvgStroke(vg)
    for row = 0, 1 do
        nvgBeginPath(vg)
        for i = 0, 24 do
            local px = cx - 24 + i * 2
            local py = y + 41 + row * 5 + math.sin(i * .42) * 1.5
            if i == 0 then nvgMoveTo(vg, px, py) else nvgLineTo(vg, px, py) end
        end
        nvgStroke(vg)
    end
    nvgRestore(vg)
    return contentY
end

function D.Action(text, callback, emphasis)
    local button = Style.Button(text, callback)
    local fill = emphasis == "primary" and {38, 83, 88, 238}
        or emphasis == "danger" and {171, 65, 36, 240}
        or {243, 248, 245, 190}
    local primary = emphasis == "primary" or emphasis == "danger"
    button:SetStyle {
        height = 46, minHeight = 46, fontSize = 16, borderRadius = 14,
        flexGrow = 1, flexShrink = 1, flexBasis = 0, minWidth = 0,
        backgroundColor = fill, textColor = primary and WHITE or TEAL,
        hoverBackgroundColor = primary and {55, 111, 111, 246}
            or emphasis == "danger" and {185, 74, 42, 248} or {210, 226, 212, 220},
        pressedBackgroundColor = primary and {30, 65, 70, 250}
            or emphasis == "danger" and {150, 58, 30, 250} or {196, 215, 201, 230},
        borderWidth = 0,
        paddingHorizontal = 12,
    }
    return button
end

local Switch = UI.Toggle:Extend("NearSightPreferenceSwitch")
function Switch:OnKeyDown(key)
    if key == KEY_RETURN or key == KEY_SPACE then self:OnClick() return true end
end

function D.Preference(id, title, description, value, callback)
    local toggle = Switch {
        id = id, value = value, width = 56, height = 48, trackWidth = 48,
        trackHeight = 26, thumbSize = 20, focusable = true,
        accessibleName = title, trackBgColor = {186, 205, 196, 200},
        trackCheckedBgColor = TEAL, trackCheckedHoverBgColor = {55, 111, 111, 255},
        trackBorderColor = BORDER, trackCheckedBorderColor = TEAL,
        thumbColor = WHITE, onChange = function(_, enabled) callback(enabled) end,
    }
    local label = Style.Text(title, 16)
    label:SetStyle {fontWeight = "bold"}
    local column = UI.Panel {flexGrow = 1, flexShrink = 1, gap = 3, pointerEvents = "none",
        children = {label, Style.Text(description, 12, C.muted)}}
    local bar = UI.Panel {width = 3, backgroundColor = {38, 83, 88, 90}, borderRadius = 2}
    return UI.Panel {
        width = "100%", minHeight = 58, gap = 12, paddingVertical = 2,
        flexDirection = "row", alignItems = "stretch",
        children = {bar, column, toggle},
    }
end

-- 音量滑条行：与开关行同构，右侧换成分轨滑条（0-100）。
function D.Volume(id, title, description, value, onChange)
    local slider = UI.Slider {id = id, min = 0, max = 100, step = 1,
        value = math.max(0, math.min(100, value or 100)),
        width = 150, height = 40, thumbSize = 18, focusable = true, accessibleName = title,
        onChange = function(_, v) onChange(math.floor(v + 0.5)) end}
    local label = Style.Text(title, 16)
    label:SetStyle {fontWeight = "bold"}
    local column = UI.Panel {flexGrow = 1, flexShrink = 1, gap = 3, pointerEvents = "none",
        children = {label, Style.Text(description, 12, C.muted)}}
    local bar = UI.Panel {width = 3, backgroundColor = {38, 83, 88, 90}, borderRadius = 2}
    return UI.Panel {
        width = "100%", minHeight = 58, gap = 12, paddingVertical = 2,
        flexDirection = "row", alignItems = "center", children = {bar, column, slider},
    }
end

function D.Note(eyebrow, text, warning)
    local accent = warning and {171, 65, 36, 200} or {84, 134, 110, 200}
    local label = Style.Text(eyebrow, 12, warning and C.orange or C.muted)
    label:SetStyle {letterSpacing = 1.5}
    local column = UI.Panel {flexGrow = 1, flexShrink = 1, gap = 4, pointerEvents = "none",
        children = {label, Style.Text(text, warning and 16 or 19)}}
    local bar = UI.Panel {width = 3, backgroundColor = accent, borderRadius = 2}
    return UI.Panel {
        width = "100%", gap = 11, paddingVertical = 3,
        flexDirection = "row", alignItems = "stretch", children = {bar, column},
    }
end

function D.Create(title, body, footer, bodyHeight, onClose)
    -- 内容右移避开滚动条，开关/滑条不再与其重叠。
    local padded = UI.Panel {width = "100%", paddingRight = 16, children = {body}}
    local scroll = UI.ScrollView {
        width = "100%", height = math.min(bodyHeight, math.max(64, UI.GetHeight() - 192)),
        scrollY = true, showScrollbar = true, bounces = false, children = {padded},
    }
    local card = Dialog {
        title = title, size = "md", titleFontSize = 22, titleFontWeight = "bold",
        backgroundColor = PAPER, titleTextColor = C.ink, headerBgColor = C.clear,
        headerHeight = 54, headerContentGap = 12, headerBorderWidth = 0,
        borderColor = BORDER, borderWidth = 1, borderRadius = 20,
        contentPadding = {14, 22, 14, 22}, contentGap = 0,
        footerPadding = {6, 22, 16, 22}, footerBorderWidth = 0,
        overlayColor = {34, 73, 79, 42},
        showCloseButton = false, closeOnOverlay = false, closeOnEscape = false,
        onClose = onClose,
    }
    card.voyageScroll, card.voyageBodyHeight = scroll, bodyHeight
    card:AddContent(scroll)
    card:SetFooter(footer)
    return card
end

return D
