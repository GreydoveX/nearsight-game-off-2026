-- 海水界面共用的颜色、线描按钮和五档调焦弧；绘制留在 UI 控件树内。
local UI = require("urhox-libs/UI")
local S = {}
S.colors = {
    ink = {40, 64, 69, 255}, muted = {71, 103, 107, 255},
    cream = {228, 243, 238, 244}, paper = {236, 247, 242, 255},
    line = {84, 134, 138, 100}, sea = {84, 165, 174, 255},
    pale = {208, 233, 227, 255}, orange = {171, 65, 36, 255},
    orangeHover = {190, 77, 42, 255}, clear = {0, 0, 0, 0},
}
local C = S.colors

local function Stroke(vg, points, color, width)
    nvgBeginPath(vg)
    nvgMoveTo(vg, points[1], points[2])
    for i = 3, #points, 2 do nvgLineTo(vg, points[i], points[i + 1]) end
    nvgStrokeColor(vg, nvgRGBA(color[1], color[2], color[3], color[4] or 255))
    nvgStrokeWidth(vg, width or 1.5)
    nvgStroke(vg)
end
S.Stroke = Stroke

local function Circle(vg, x, y, radius, color)
    nvgBeginPath(vg)
    nvgCircle(vg, x, y, radius)
    nvgStrokeColor(vg, nvgRGBA(color[1], color[2], color[3], color[4] or 255))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- Original, consistent 24-unit line glyphs; buttons retain native pointer/cancel behavior.
local Icon = UI.Widget:Extend("NearSightInkIcon")
function Icon:Render(vg)
    local l = self:GetAbsoluteLayout()
    local parent = self.parent
    local active = parent and (parent.props.selected or parent.state.hovered or UI.GetFocus() == parent)
    local color = active and C.orange or C.ink
    if parent and parent.props.disabled then color = {71, 103, 107, 110} end
    nvgSave(vg)
    local size=self.props.glyphSize or 24
    nvgTranslate(vg, l.x + (l.w - size) / 2, l.y + (l.h - size) / 2)
    nvgScale(vg,size/24,size/24)
    local function line(p) Stroke(vg, p, color) end
    local name = self.props.icon
    if name == "pause" then line({8, 4, 8, 20}) line({16, 4, 16, 20})
    elseif name == "hint" then
        Circle(vg, 12, 9, 6, color) line({8, 14, 9, 18, 15, 18, 16, 14}) line({10, 21, 14, 21})
    elseif name == "bag" then
        line({7, 7, 7, 5, 9, 2, 15, 2, 17, 5, 17, 7})
        line({5, 7, 19, 7, 21, 11, 21, 21, 3, 21, 3, 11, 5, 7})
        line({3, 13, 21, 13}) line({9, 13, 9, 16, 15, 16, 15, 13})
    elseif name == "pen" then
        line({4, 20, 6, 14, 16, 3, 20, 7, 10, 18, 4, 20})
        line({6, 14, 10, 18}) line({13, 6, 17, 10}) line({7, 17, 4, 20})
    elseif name == "key" then
        Circle(vg, 8, 8, 5, color) line({12, 12, 21, 21}) line({17, 17, 20, 14}) line({20, 20, 23, 17})
    elseif name == "rod" then line({3, 22, 15, 2, 21, 6, 21, 17, 18, 20, 15, 18})
    elseif name == "fish" then
        line({3, 12, 8, 6, 15, 6, 20, 12, 15, 18, 8, 18, 3, 12, 1, 7, 1, 17, 3, 12})
        Circle(vg, 15, 10, 0.7, color)
    elseif name == "talk" then
        line({4, 4, 19, 4, 22, 8, 22, 15, 18, 18, 9, 18, 3, 22, 4, 17, 1, 14, 1, 8, 4, 4})
    elseif name == "left" or name == "right" then
        if name == "right" then nvgTranslate(vg, 24, 0) nvgScale(vg, -1, 1) end
        nvgBeginPath(vg) nvgArc(vg, 12, 12, 8, -2.4, 2.4, NVG_CW)
        nvgStrokeColor(vg, nvgRGBA(color[1], color[2], color[3], color[4])) nvgStrokeWidth(vg, 1.5) nvgStroke(vg)
        line({3, 3, 3, 9, 9, 9})
    elseif name == "reset" then
        line({2, 8, 2, 2, 8, 2}) line({16, 2, 22, 2, 22, 8})
        line({2, 16, 2, 22, 8, 22}) line({16, 22, 22, 22, 22, 16}) Circle(vg, 12, 12, 3, color)
    elseif name == "minus" then line({5, 12, 19, 12})
    elseif name == "plus" then line({5, 12, 19, 12}) line({12, 5, 12, 19})
    elseif name == "close" then line({5, 5, 19, 19}) line({19, 5, 5, 19})
    end
    nvgRestore(vg)
    if parent and parent.props.selected then
        Stroke(vg, {l.x + 11, l.y + l.h - 2, l.x + l.w - 11, l.y + l.h - 2}, C.orange, 2)
    end
end

function S.Text(text, size, color)
    return UI.Label {text = text, fontSize = size or 15, fontColor = color or C.ink,
        whiteSpace = "normal", lineHeight = 1.4, flexShrink = 1, pointerEvents = "none"}
end

local InkButton = UI.Button:Extend("NearSightInkButton")
function InkButton:OnKeyDown(key)
    if key == KEY_RETURN or key == KEY_SPACE then self:OnClick() return true end
end
function InkButton:Render(vg)
    UI.Button.Render(self, vg)
    if not self.props.disabled and self.props.text ~= "" and (self.state.hovered or UI.GetFocus() == self) then
        local l = self:GetAbsoluteLayout()
        Stroke(vg, {l.x + l.w * 0.35, l.y + l.h - 7, l.x + l.w * 0.65, l.y + l.h - 7}, C.orange, 1.5)
    end
end

function S.Button(text, fn, primary)
    local btn = InkButton {text = text, height = 48, minHeight = 48, fontSize = 16,
        minFontSize = 13, paddingHorizontal = 12, paddingVertical = 4,
        borderRadius = 0, borderWidth = 0, backgroundColor = C.clear,
        hoverBackgroundColor = {236, 247, 242, 42}, pressedBackgroundColor = {236, 247, 242, 80},
        disabledBackgroundColor = C.clear, disabledTextColor = {71, 103, 107, 125},
        textColor = primary and C.orange or C.ink, boxShadow = false, hoverBoxShadow = false,
        pressedBoxShadow = false, focusable = true, onClick = fn}
    return btn
end

function S.IconButton(name, fn, label)
    local btn = S.Button("", fn)
    btn:SetStyle {width = 48, height = 48, padding = 0}
    btn.props.accessibleName = label or name
    btn:AddChild(Icon {icon = name, width = "100%", height = "100%", pointerEvents = "none"})
    return btn
end
S.Icon = Icon

-- 马克笔底版：淡奶油黄笔触，两端斜切模拟起收笔，中带叠涂更亮。
-- 用于心声与提示文字，保证任何背景下可读。
local Marker = UI.Panel:Extend("NearSightMarkerPanel")
function Marker:Render(vg)
    local l = self:GetAbsoluteLayout()
    if l.w < 8 or l.h < 8 then return end
    local color = self.props.markerColor or {252, 242, 203}
    local alpha = self.props.markerAlpha or 235
    nvgSave(vg)
    nvgShapeAntiAlias(vg, 1)
    nvgBeginPath(vg)
    nvgMoveTo(vg, l.x + 2, l.y + 2)
    nvgLineTo(vg, l.x + l.w - 6, l.y)
    nvgLineTo(vg, l.x + l.w - 1, l.y + l.h - 4)
    nvgLineTo(vg, l.x + 7, l.y + l.h)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(color[1], color[2], color[3], alpha))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, l.x + 7, l.y + l.h * .2)
    nvgLineTo(vg, l.x + l.w - 9, l.y + l.h * .14)
    nvgLineTo(vg, l.x + l.w - 5, l.y + l.h * .6)
    nvgLineTo(vg, l.x + 4, l.y + l.h * .64)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 253, 236, math.floor(alpha * .5)))
    nvgFill(vg)
    nvgRestore(vg)
    UI.Panel.Render(self, vg)
end
S.Marker = Marker

local Arc = UI.Panel:Extend("NearSightFocusArc")
S.wheelPitch=68
function S.WheelIndex(start,dy,count) return math.max(1,math.min(count,start-dy/S.wheelPitch)) end
function S.WheelSettle(current,target,dt)
    local v=current+(target-current)*(1-math.exp(-22*dt))
    return math.abs(v-target)<.002 and target or v
end
function Arc:Init(props)
    props = props or {}
    props.width = props.width or 90
    if props.height==nil and (props.top==nil or props.bottom==nil) then props.height=344 end
    props.minHeight = props.minHeight or 0
    props.pointerEvents = "auto"
    props.overflow="hidden"
    UI.Panel.Init(self, props)
    self.value_, self.disabled_, self.buttons = 100, false, {}
    self.callback, self.cancelCallback = props.onSelect, props.onCancel
    for i, value in ipairs({100, 75, 50, 25, 0}) do
        local button = S.Button(tostring(value), function() self:Select(value) end)
        button:SetStyle {position = "absolute", top = "50%", marginTop = (i-1)*S.wheelPitch-24,
            left = 22, width = 52, height = 48,
            paddingHorizontal = 0, fontSize = 18}
        self.buttons[i] = button
        self:AddChild(button)
    end
    self:SetValue(100)
    -- A single hit surface owns the whole engraved arc, including spaces between ticks.
    self.dragSurface = UI.Panel {position="absolute",left=0,top=0,right=0,bottom=0,
        onPointerDown=function(e)
            if self.disabled_ then return end
            if self.dragId then self:CancelDrag() return end
            if not e:IsPrimaryAction() then return end
            self.dragId,self.dragY,self.dragValue=e.pointerId,e.y,self.value_
            self.dragIndex=(100-self.value_)/25+1
            self.moved=false
            if self.callback then self.callback(self.value_,false) end
            e:StopPropagation()
        end,
        onPointerMove=function(e)
            if self.dragId~=e.pointerId then return end
            local dy=e.y-self.dragY
            if math.abs(dy)>8 then self.moved=true end
            if self.moved then
                self.visualIndex=S.WheelIndex(self.dragIndex,dy,5)
                local value=100-(math.floor(self.visualIndex+.5)-1)*25
                if value~=self.value_ then self:SetValue(value) if self.callback then self.callback(value,false) end end
                self:LayoutWheel()
            end
            e:StopPropagation()
        end,
        onPointerUp=function(e)
            if self.dragId~=e.pointerId then return end
            self.dragId=nil
            if not self.moved then
                local best,distance=self.value_,math.huge
                for i,b in ipairs(self.buttons) do local l=b:GetAbsoluteLayout() local d=b:IsVisible() and math.abs(e.y-l.y-l.h/2) or math.huge
                    if d<distance then best,distance=100-(i-1)*25,d end end
                self:SetValue(best)
            end
            if self.callback then self.callback(self.value_,true) end
            e:StopPropagation()
        end,
        onPointerCancel=function() self:CancelDrag() end,
        onPinchStart=function() self:CancelDrag() end}
    self:AddChild(self.dragSurface)
end
function Arc:CancelDrag()
    if self.dragId==nil then return end
    self.dragId=nil
    self:SetValue(self.dragValue)
    if self.cancelCallback then self.cancelCallback() end
end
function Arc:SetValue(value)
    self.value_ = math.max(0, math.min(100, math.floor(value / 25 + 0.5) * 25))
    self.targetIndex=(100-self.value_)/25+1
    self.visualIndex=self.visualIndex or self.targetIndex
    for i, button in ipairs(self.buttons) do
        local selected = (100 - (i - 1) * 25) == self.value_
        button:SetStyle {textColor = selected and C.orange or C.ink}
        button.props.selected = selected
    end
end
function Arc:LayoutWheel()
    for i,b in ipairs(self.buttons) do
        local d=i-(self.visualIndex or 1)
        b:SetStyle {top="50%",marginTop=d*S.wheelPitch-24,left=22+math.min(24,d*d*5),
            fontSize=100-(i-1)*25==self.value_ and 20 or 17}
        b:SetVisible(math.abs(d)<2.45)
    end
end
function Arc:Tick(dt)
    if not self.dragId then self.visualIndex=S.WheelSettle(self.visualIndex or 1,self.targetIndex or 1,dt) end
    self:LayoutWheel()
end
function Arc:GetValue() return self.value_ end
function Arc:SetDisabled(disabled)
    self.disabled_ = disabled
    for _, button in ipairs(self.buttons) do button:SetDisabled(disabled) end
end
function Arc:Select(value)
    if self.disabled_ then return end
    self:SetValue(value)
    if self.callback then self.callback(self.value_,true) end
end
function Arc:OnWheel(_, dy)
    if dy ~= 0 then self:Select(self.value_ + (dy > 0 and 25 or -25)) end
    return true
end
function Arc:Render(vg)
    local l = self:GetAbsoluteLayout()
    -- Same traveling wheel as the opening menu; the center is the selected detent.
    for i = 1, 5 do
        local d=i-(self.visualIndex or 1)
        local selected = 100 - (i - 1) * 25 == self.value_
        local x,y=l.x+8+math.min(24,d*d*5),l.y+l.h/2+d*S.wheelPitch
        if y>l.y+12 and y<l.y+l.h-12 then Stroke(vg,{x,y,x+12,y},selected and C.orange or C.ink,selected and 2 or 1.4) end
        if i < 5 then
            for j = 1, 4 do
                local t = j / 5
                local tickX=l.x+8+math.min(24,(d+t)^2*5)
                local tickY=y+S.wheelPitch*t
                if tickY>l.y+12 and tickY<l.y+l.h-12 then Stroke(vg,{tickX,tickY,tickX+5,tickY},C.line,1) end
            end
        end
    end
end
S.FocusArc = Arc

local Ring=UI.Panel:Extend("NearSightClockRing")
function Ring:Init(props)
    props=props or {}
    local function angle(e)
        local l=self:GetAbsoluteLayout()
        return math.deg(math.atan(e.x-l.x-l.w/2,-(e.y-l.y-l.h/2)))%360
    end
    local platform=GetPlatform()
    self.touchClock=platform=="Android" or platform=="iOS"
    props.pointerEvents="auto"
    props.onPointerDown=function(e)
        if self.props.disabled or not e:IsPrimaryAction() or self.dragId then return end
        local l=self:GetAbsoluteLayout()
        local r=math.sqrt((e.x-l.x-l.w/2)^2+(e.y-l.y-l.h/2)^2)
        if r<(self.touchClock and 14 or 48) and not self.tapToExit then return end
        self.dragId=e.pointerId
        self.startX,self.startY=e.x,e.y
        self.moved=false
        self:SetState{dragging=true}
        if not self.tapToExit then
            self.value_=angle(e) self.props.onChange(self,self.value_)
        end
        e:StopPropagation()
    end
    props.onPointerMove=function(e)
        if self.dragId~=e.pointerId then return end
        if (e.x-self.startX)^2+(e.y-self.startY)^2>=64 then self.moved=true end
        if self.moved or not self.tapToExit then
            self.value_=angle(e) self.props.onChange(self,self.value_)
        end
        e:StopPropagation()
    end
    props.onPointerUp=function(e)
        if self.dragId~=e.pointerId then return end
        self.dragId=nil self:SetState{dragging=false}
        e:StopPropagation()
        if self.tapToExit and not self.moved and (e.x-self.startX)^2+(e.y-self.startY)^2<64 then
            self.props.onTapExit() return
        end
        self.value_=math.floor(angle(e)/30+0.5)*30%360
        self.props.onChangeEnd(self,self.value_)
        self.tapToExit=self.touchClock and self.moved
    end
    props.onPointerCancel=function() self:CancelDrag() end
    props.onPinchStart=function() self:CancelDrag() end
    UI.Panel.Init(self,props) self.value_=props.value or 300
end
function Ring:CancelDrag()
    self.dragId=nil self:SetState{dragging=false}
    if self.props.onCancel then self.props.onCancel() end
end
function Ring:SetValue(value) self.value_=value end
function Ring:GetValue() return self.value_ end
function Ring:SetDisabled(value) self.props.disabled=value end
S.ClockRing=Ring
return S
