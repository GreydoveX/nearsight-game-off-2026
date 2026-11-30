-- 《近视》v0.18：拨动菜单、离散调焦、钟面宽环与头顶对话。回调只报告意图；进度、谜题和启航计时均由 main 决定。
local UI = require("urhox-libs/UI")
local Style = require("NearSightStyle")
local Dialogs = require("NearSightDialogs")
local Speech = require("NearSightSpeech")

---@class NearSightCallbacks
---@field pause? fun()
---@field settings? fun()
---@field inventory? fun()
---@field motion? fun(enabled: boolean)
---@field tutorial? fun(enabled: boolean)
---@field clarity? fun(value: number, released: boolean)
---@field menu? fun(index: integer, released: boolean)
---@field interact? fun()
---@field rotate? fun(delta: number)
---@field resetCamera? fun()
---@field selectItem? fun(id: string)
---@field showHint? fun()
---@field goMenu? fun()
---@field restartLevel? fun()
---@field confirmNew? fun()
---@field cancelNew? fun()
---@field closeCard? fun()
---@field cardAction? fun(action: string)
---@field zoom? fun(delta: number)
---@field clockAngle? fun(degrees: number, released: boolean)
---@field cancelGesture? fun()
---@field mapDestination? fun()
---@field pushEasel? fun()
---@field cancelEasel? fun()
---@field endingPause? fun()

---@class NearSightHUD
---@field focusArc table?
---@field cardFocusArc table?
---@field latestItems table[]
---@field focusButtons Button[]
---@field bagButton Button?
---@field menuSeen boolean
---@field keyboardIndex integer
---@field callbacks NearSightCallbacks
---@field root Panel?
---@field menuPanel Panel?
---@field gamePanel Panel?
---@field chapterLabel Label?
---@field titleLabel Label?
---@field goalLabel Label?
---@field clarityLabel Label?
---@field claritySlider Slider?
---@field inventoryPanel Panel?
---@field messageLabel Label?
---@field nearestLabel Label?
---@field progressLabel Label?
---@field menuButtons Button[]
---@field menuTitles Label[]
---@field itemButtons table<string, Button>
---@field gameButtons Button[]
---@field pauseButton Button?
---@field hintButton Button?
---@field lateHintButton Button?
---@field card Modal?
---@field cardBody Panel?
---@field cardFooter Panel?
---@field cardSlider table?
---@field cardHand Panel?
---@field cardValue Label?
---@field mapDrawing Panel?
---@field forestButton Button?
---@field cardClaritySlider Slider?
---@field cardClarityLabel Label?
---@field dialogueText Label?
---@field dialogueThought Label?
---@field dialogueImage Label?
---@field dialogueAction Button?
---@field dialoguePicture Panel?
---@field thoughtPanel Panel?
---@field lastClarity number
---@field busy boolean
---@field disposed boolean
---@field hasSave boolean
---@field panActive boolean
---@field panMoved boolean
---@field panCancelled boolean
---@field syncing boolean
---@field cardKind string
---@field dialogueActionId string
local HUD = {}
HUD.__index = HUD

local C = Style.colors
local Text, Button = Style.Text, Style.Button

local function SetText(label, value)
    if label and label:GetText() ~= value then label:SetText(value) end
end

---@param callbacks NearSightCallbacks
---@return NearSightHUD
function HUD.New(callbacks)
    local instance = setmetatable({}, HUD)
    instance:init(callbacks)
    return instance
end

---@param callbacks NearSightCallbacks
function HUD:init(callbacks)
    self.callbacks = callbacks or {}
    self.focusArc, self.cardFocusArc = nil, nil
    self.latestItems, self.focusButtons = {}, {}
    self.menuSeen, self.keyboardIndex = false, 1
    self.root, self.menuPanel, self.gamePanel = nil, nil, nil
    self.chapterLabel, self.titleLabel, self.goalLabel = nil, nil, nil
    self.clarityLabel, self.claritySlider = nil, nil
    self.inventoryPanel, self.messageLabel, self.nearestLabel = nil, nil, nil
    self.progressLabel = nil
    self.menuButtons, self.menuTitles, self.itemButtons, self.gameButtons = {}, {}, {}, {}
    self.card, self.cardBody, self.cardFooter = nil, nil, nil
    self.cardSlider, self.cardHand, self.cardValue = nil, nil, nil
    self.mapDrawing, self.forestButton = nil, nil
    self.cardClaritySlider, self.cardClarityLabel, self.cardFocusArc = nil, nil, nil
    self.dialogueText, self.dialogueThought, self.dialogueImage, self.dialogueAction = nil, nil, nil, nil
    self.dialogueActionId, self.lastClarity = "", 100
    self.dialoguePicture, self.thoughtPanel, self.pictureKey = nil, nil, ""
    self.cardKind = ""
    self.menuIndex, self.panStartIndex, self.panIndex = 1, 1, 1
    self.panActive, self.panMoved, self.panCancelled, self.syncing = false, false, false, false
    self.inventorySignature, self.selectedId, self.menuRefreshKey = "<unbound>", "<unbound>", ""
    self.hasSave, self.busy, self.disposed = false, false, false
    self.tutorialEnabled, self.tutorialActive, self.hudLevel = true, false, 0
    self.manualHints, self.hintsOpen, self.hintAvailable = false, false, false
    self.guidanceMessage = ""
    UI.Init {theme = "default-taptap", scale = UI.Scale.DEFAULT}
end

function HUD:CancelGestures()
    for _,arc in pairs({self.focusArc,self.cardFocusArc}) do arc.dragId=nil end
    self.menuDragId=nil
    for _, slider in pairs({self.claritySlider, self.cardClaritySlider, self.cardSlider}) do
        -- The clock handles move/up by pointer ID; clearing only visual state
        -- leaves a cancelled pointer able to resume and commit the old drag.
        slider.dragId=nil
        slider:SetState {dragging = false, hovered = false, pressed = false}
    end
    self.panActive, self.panCancelled = false, true
end

function HUD:_Call(name, ...)
    if self.disposed then return end
    local callback = self.callbacks[name]
    if callback then callback(...) end
end

-- Only UI selection feedback is local; never schedules/starts a level.
---@param index integer
function HUD:_MenuFeedback(index)
    self.menuIndex = index
    self.menuTargetIndex=index
    self.menuDisplayIndex=self.menuDisplayIndex or index
    self:_LayoutMenu(self.menuDragId and self.menuVisualIndex or self.menuDisplayIndex)
    for i,b in ipairs(self.menuButtons) do b:SetDisabled(self.busy or (i==4 and not self.hasSave)) end
end

function HUD:_LayoutMenu(index)
    for i,b in ipairs(self.menuButtons) do
        local d=i-index
        b:SetStyle {top="37%",marginTop=d*Style.wheelPitch-26,left=20+math.min(44,d*d*12),
            textColor=i==self.menuIndex and C.orange or C.muted,fontSize=i==self.menuIndex and 23 or 18}
        b:SetVisible(math.abs(d)<3.55)
    end
end

function HUD:_BuildMenu()
    local title = UI.Panel {position = "absolute", left = 24, top = 24,
        width = "60%", maxWidth = 500, pointerEvents = "none",
        children = {Text("近视", 64)}}
    self.menuButtons={}
    local wheel=UI.Panel {position="absolute",right="2%",top="21%",width=220,height="64%",minHeight=270,overflow="hidden"}
    for i,titleText in ipairs({"往下调","再往下调","开始游戏","继续游戏"}) do
        local b=Button(titleText,function() self:_Call("menuActivate",i) end)
        b:SetStyle {position="absolute",width=170,height=52}
        self.menuButtons[i]=b wheel:AddChild(b)
    end
    self.menuDragSurface=UI.Panel {position="absolute",left=0,top=0,right=0,bottom=0,
        onPointerDown=function(e)
            if self.busy then return end
            if self.menuDragId then self.menuDragId=nil self:_Call("cancelGesture") return end
            if not e:IsPrimaryAction() then return end
            self.menuDragId,self.menuDragY,self.menuStartIndex=e.pointerId,e.y,self.menuIndex
            self.menuDragX=e.x
            self.menuVisualIndex,self.menuMoved=self.menuIndex,false
            self:_Call("menu",self.menuIndex,false) e:StopPropagation()
        end,
        onPointerMove=function(e)
            if self.menuDragId~=e.pointerId then return end
            local dy=e.y-self.menuDragY
            if (e.x-self.menuDragX)^2+dy^2>64 then self.menuMoved=true end
            if self.menuMoved then
                self.menuVisualIndex=Style.WheelIndex(self.menuStartIndex,dy,#self.menuButtons)
                self.menuDisplayIndex=self.menuVisualIndex
                local selected=math.floor(self.menuVisualIndex+0.5)
                if selected~=self.menuIndex then self.menuIndex=selected self:_Call("menu",selected,false) end
                self:_LayoutMenu(self.menuVisualIndex)
            end
            e:StopPropagation()
        end,
        onPointerUp=function(e)
            if self.menuDragId~=e.pointerId then return end
            self.menuDragId=nil
            local index=self.menuIndex
            local activate=false
            if not self.menuMoved and (e.x-self.menuDragX)^2+(e.y-self.menuDragY)^2<=64 then
                for i,b in ipairs(self.menuButtons) do
                    local l=b:GetAbsoluteLayout()
                    if b:IsVisible() and e.x>=l.x and e.x<=l.x+l.w and e.y>=l.y and e.y<=l.y+l.h then
                        index,activate=i,true break
                    end
                end
            end
            self.menuTargetIndex=index self:_Call("menu",index,true)
            if activate then self:_Call("menuActivate",index) end
            e:StopPropagation()
        end,
        onPointerCancel=function() self.menuDragId=nil self:_Call("cancelGesture") end,
        onPinchStart=function() self.menuDragId=nil self:_Call("cancelGesture") end}
    wheel:AddChild(self.menuDragSurface)
    local settings=Style.IconButton("pause",function() self:_Call("settings") end,"设置")
    settings:SetStyle {position="absolute",right=4,top=4}
    return UI.Panel {position = "absolute", left = 0, top = 0, right = 0, bottom = 0,
        pointerEvents = "box-none", children = {title,wheel,settings}}
end

function HUD:_BuildGame()
    self.chapterLabel = Text("03", 34, C.orange)
    self.titleLabel = Text("小镇酒馆", 22)
    self.chapterLabel:SetStyle {width = 64, height = 56, whiteSpace = "nowrap", flexShrink = 0}
    self.titleLabel:SetStyle {width = 280, height = 44, whiteSpace = "nowrap"}
    local heading = UI.Panel {position = "absolute", top = 8, left = 14, width = "65%", height = 56,
        flexDirection = "row", alignItems = "center", gap = 22, pointerEvents = "none",
        children = {self.chapterLabel, self.titleLabel}}
    self.headingPanel=heading
    local hint = Style.IconButton("hint", function()
        if self.hintAvailable and not self.busy then self:_Call("showHint") end
    end, "提示")
    self.hintButton,self.lateHintButton=hint,hint
    self.hintIcon=hint:GetChildren()[1]
    hint:SetStyle{position="absolute",left=0,top=0,zIndex=5,visible=false}
    local pause = Style.IconButton("pause", function() self:_Call("pause") end, "暂停")
    self.pauseButton = pause
    self.gameButtons = {hint, pause}
    local top = UI.Panel {position = "absolute", top = 4, right = 4, flexDirection = "row", gap = 10,
        pointerEvents = "box-none", children = {pause}}
    self.focusArc = Style.FocusArc {position = "absolute", top = 76, right = 14, bottom = 128, minHeight = 0,
        onSelect = function(value,released) self:_Call("clarity", value, released) end,
        onCancel = function() self:_Call("cancelGesture") end}
    self.inventoryPanel = UI.Panel {position = "absolute", left = 10, bottom = 12,
        maxWidth = "52%", flexDirection = "row", flexWrap = "wrap", gap = 6, pointerEvents = "box-none"}

    local left = Style.IconButton("left", function() self:_Call("rotate", -15) end, "向左转")
    local right = Style.IconButton("right", function() self:_Call("rotate", 15) end, "向右转")
    local reset = Style.IconButton("reset", function() self:_Call("resetCamera") end, "复位")
    local minus = Style.IconButton("minus", function() self:_Call("zoom", -0.2) end, "缩小")
    local plus = Style.IconButton("plus", function() self:_Call("zoom", 0.2) end, "放大")
    for _, btn in ipairs({left, right, reset, minus, plus}) do table.insert(self.gameButtons, btn) end
    local camera = UI.Panel {position = "absolute", right = 0, bottom = 8, gap = 0,
        pointerEvents = "box-none", children = {
            UI.Panel {flexDirection = "row", gap = 6, pointerEvents = "box-none", children = {left, right, reset}},
            UI.Panel {flexDirection = "row", gap = 6, justifyContent = "flex-end", pointerEvents = "box-none", children = {minus, plus}}}}
    self.cameraControls=camera
    self.mapBubble=Speech {visible=false,onClick=function()
        if self.mapBubble.active then self:_Call("mapDestination") end
    end}
    local function easelBubble(label,callback,left,top)
        local button=Button(label,callback)
        button:SetStyle{position="absolute",left=left,top=top,width=144,height=48,
            borderRadius=24,backgroundColor=C.paper,hoverBackgroundColor={240,248,243,255},
            pressedBackgroundColor={209,230,220,255},fontSize=16}
        return button
    end
    self.easelPushButton=easelBubble("移动画架",function() self:_Call("pushEasel") end,78,0)
    self.easelLeftButton=easelBubble("向左旋转",function() self:_Call("turnEasel",-1) end,0,60)
    self.easelRightButton=easelBubble("向右旋转",function() self:_Call("turnEasel",1) end,156,60)
    self.easelCloseButton=Style.IconButton("close",function() self:_Call("cancelEasel") end,"关闭画架动作")
    self.easelCloseButton:SetStyle{position="absolute",left=260,top=0,width=36,height=36,minHeight=36}
    self.easelCancelButton=easelBubble("取消选择",function() self:_Call("cancelEasel") end,78,0)
    -- Three individual action bubbles, with open scene space between them.
    self.easelControls=UI.Panel{position="absolute",width=300,height=108,
        backgroundColor=C.clear,borderWidth=0,boxShadow=false,pointerEvents="box-none",visible=false,children={
            self.easelPushButton,self.easelLeftButton,self.easelRightButton,self.easelCloseButton,self.easelCancelButton}}
    -- 短消息也垫马克笔底版，居中显示于底部。
    self.messageLabel = UI.Label {text = "", fontSize = 14, fontColor = C.ink,
        width = "100%", whiteSpace = "normal", textAlign = "center", verticalAlign = "middle",
        maxLines = 2, lineHeight = 1.4, pointerEvents = "none"}
    self.messageMarker = Style.Marker {position = "absolute", pointerEvents = "none",
        visible = false, children = {self.messageLabel}}
    return UI.Panel {position = "absolute", left = 0, top = 0, right = 0, bottom = 0,
        pointerEvents = "box-none", children = {heading, top, self.focusArc,
            self.inventoryPanel, camera, self.messageMarker,self.mapBubble,self.easelControls}}
end
function HUD:UpdateEasel(visible,point,selecting)
    self.easelControls:SetVisible(visible)
    if not visible then return end
    local w,h=graphics:GetWidth()/UI.GetScale(),graphics:GetHeight()/UI.GetScale()
    for _,button in ipairs({self.easelPushButton,self.easelLeftButton,self.easelRightButton,self.easelCloseButton}) do
        button:SetVisible(not selecting)
    end
    self.easelCancelButton:SetVisible(selecting==true)
    local height=selecting and 48 or 108
    self.easelControls:SetStyle{height=height,left=math.max(12,math.min(w-500,point.x*w-150)),
        top=math.max(78,math.min(h-height-120,point.y*h-height-12))}
end
function HUD:UpdateMapBubble(visible,screenPoint,data,clarity,active)
    if not self.mapBubble or not self.gamePanel then return end
    self.mapBubble:SetVisible(visible)
    if not visible then
        if self.thoughtKey=="map:voyager" then self:ClearThought() end
        return
    end
    self.mapBubble:SetContent(data,clarity,active)
    local l=self.gamePanel:GetAbsoluteLayout() local scale=UI.GetScale()
    local width=self.mapBubble.bodyWidth local height=self.mapBubble.contentHeight
    local x=screenPoint.x*graphics:GetWidth()/scale-l.x+8
    local y=screenPoint.y*graphics:GetHeight()/scale-l.y-height-12
    x=math.max(12,math.min(l.w-200-width,x))
    y=math.max(8,math.min(l.h-height-120,y))
    if y<70 then x=math.max(math.min(300,l.w-width-200),x) end
    self.mapBubble:SetStyle {left=x,top=y}
end

function HUD:Build(backgroundWidget)
    assert(not self.disposed, "NearSightUI has been disposed")
    if self.root then return self.root end
    backgroundWidget:SetStyle {position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%", zIndex = 0}
    self.menuPanel, self.gamePanel = self:_BuildMenu(), self:_BuildGame()
    self.root = UI.Panel {width = "100%", height = "100%", pointerEvents = "box-none",
        children = {backgroundWidget, UI.SafeAreaView {width = "100%", height = "100%",
            padding = 18, nativeMenuInset = true, pointerEvents = "box-none", zIndex = 1,
            children = {UI.Panel {width = "100%", height = "100%", pointerEvents = "box-none",
                children = {self.gamePanel, self.menuPanel}}}}}}
    -- 心声与引导提示共用马克笔底版，任何背景下保持可读。
    self.thoughtText=Text("",15,C.ink)
    self.thoughtText:SetStyle{width="100%",height=30,textAlign="center",whiteSpace="nowrap",
        verticalAlign="middle",pointerEvents="none"}
    self.thoughtMarker=Style.Marker{position="absolute",width=348,height=44,paddingHorizontal=14,paddingVertical=7,
        pointerEvents="none",zIndex=6,visible=false,children={self.thoughtText}}
    self.root:AddChild(self.thoughtMarker)
    self.guideText=Text("",14,C.ink)
    self.guideText:SetStyle{width="100%",textAlign="center",whiteSpace="normal",lineHeight=1.4,maxLines=3,pointerEvents="none"}
    self.guideMarker=Style.Marker{position="absolute",left=24,bottom=128,width=264,height=60,
        paddingHorizontal=12,paddingVertical=6,pointerEvents="none",visible=false,children={self.guideText}}
    self.root:AddChild(self.guideMarker)
    self.achievementName=Text("",19,C.ink)
    self.achievementToast=UI.Panel{position="absolute",top=24,width="100%",alignItems="center",
        pointerEvents="none",zIndex=8,visible=false,children={UI.Panel{backgroundColor=C.paper,
            paddingHorizontal=20,paddingVertical=9,gap=3,pointerEvents="none",
            children={Text("成就解锁",12,C.orange),self.achievementName}}}}
    self.root:AddChild(self.achievementToast)
    -- Same help control on a scene overlay: conversations and the clock must
    -- not cover it. Its position still follows the HUD's safe-area rectangle.
    self.root:AddChild(assert(self.hintButton))
    self.thoughtTime=0 self.thoughtNext={}
    UI.SetRoot(self.root)
    self:Refresh {level = 0, clarity = 75, menuIndex = 1, inventory = {}}
    return self.root
end

function HUD:_Inventory(items, selected, busy)
    self.latestItems = items
    local ids = {}
    for _, item in ipairs(items) do ids[#ids + 1] = item.id end
    local signature = table.concat(ids, "|")..":"..tostring(self.inventoryExpanded==true)
    if signature ~= self.inventorySignature and self.inventoryPanel then
        local children = self.inventoryPanel:GetChildren()
        for i = #children, 1, -1 do children[i]:Destroy() end
        self.itemButtons = {}
        for _, item in ipairs(items) do
            local id = item.id
            local btn = Style.IconButton(id, function() self:_Call("selectItem", id) end, item.name)
            self.itemButtons[id] = btn
            if self.inventoryExpanded then
                local name=Text(item.name,13,C.ink)
                name:SetStyle{width=72,height=22,whiteSpace="nowrap",textAlign="center"}
                self.inventoryPanel:AddChild(UI.Panel{width=72,height=74,alignItems="center",pointerEvents="box-none",children={btn,name}})
            else self.inventoryPanel:AddChild(btn) end
        end
        self.bagButton = Style.IconButton("bag", function() self:_Call("inventory") end, "行囊")
        self.inventoryPanel:AddChild(self.bagButton)
        if self.inventoryExpanded and #items==0 then
            local empty=Text("行囊还是轻的。",14,C.muted)
            empty:SetStyle{width=160,height=48,whiteSpace="nowrap"} self.inventoryPanel:AddChild(empty)
        end
        self.inventorySignature = signature
    end
    for id, btn in pairs(self.itemButtons) do
        btn.props.selected = id == selected
        btn:SetDisabled(busy)
    end
    if self.bagButton then self.bagButton:SetDisabled(busy) end
    self.selectedId = selected
end

function HUD:Refresh(model)
    if self.disposed or not self.root then return end
    local level, busy = model.level or 0, model.busy == true
    self.busy, self.hasSave = busy, model.hasSave == true
    self.reducedMotion=model.reducedMotion==true
    self.hudLevel=level
    self.tutorialEnabled=model.tutorialEnabled~=false
    local manualHints,hintsOpen=model.manualHints==true,model.hintsOpen==true
    if manualHints and (not hintsOpen or not self.manualHints) then self:ClearHint() end
    self.manualHints,self.hintsOpen=manualHints,hintsOpen
    self.tutorialActive=model.tutorialActive==true
    self.cameraControls:SetVisible(self.cardKind~="clock")
    self.inventoryPanel:SetVisible(self.cardKind~="clock")
    local guide=model.guide or ""
    if guide~=self.guideKey then self.guideKey=guide self.guideAge=0 SetText(self.guideText,guide) end
    self.menuPanel:SetVisible(level == 0)
    self.gamePanel:SetVisible(level > 0 and self.cardKind~="ending")
    self:_MenuFeedback(model.menuIndex or 1)
    self.lastClarity = math.floor((model.clarity or 100) / 25 + 0.5) * 25
    self.focusArc:SetValue(self.lastClarity)
    self.focusArc:SetDisabled(busy)
    self:_SyncCardClarity(self.lastClarity)
    SetText(self.chapterLabel, string.format("%02d", model.displayIndex or level))
    SetText(self.titleLabel, model.title or "")
    local message = model.message or ""
    self.guidanceMessage=message
    SetText(self.messageLabel, message)

    for _, btn in ipairs(self.gameButtons) do
        if btn == self.pauseButton then btn:SetDisabled(model.canPause ~= true)
        else btn:SetDisabled(busy) end
    end
    self:_Inventory(model.inventory or {}, model.selectedItem or "", busy)
    self:_RefreshGuidance()
    if not self.menuSeen and level == 0 then
        self.menuSeen = true
        UI.SetFocus(self.menuButtons[1])
    end
end

local function GuidanceHeight(text,width,maxLines)
    local limit=math.max(1,math.floor(width/14)) local lines=0
    for line in (text.."\n"):gmatch("([^\n]*)\n") do
        lines=lines+math.max(1,math.ceil((utf8.len(line) or 0)/limit))
    end
    return math.min(maxLines,math.max(1,lines))*22+8
end

function HUD:_RefreshHintControl()
    if not self.hintButton then return end
    local surface=self.hudLevel>0 and (self.cardKind=="" or self.cardKind=="dialogue" or self.cardKind=="clock")
    self.hintAvailable=surface and not self.busy
    self.hintButton:SetVisible(surface)
    self.hintButton:SetDisabled(not self.hintAvailable)
    if not self.hintAvailable and UI.GetFocus()==self.hintButton then UI.SetFocus(nil) end
    local text=self.manualHints and (self.hintsOpen and "收起提示" or "显示提示") or ""
    if self.hintButton.props.text~=text then self.hintButton:SetText(text) end
    self.hintButton.props.accessibleName=self.manualHints and text or "提示"
    self.hintIcon:SetVisible(not self.manualHints)
    local scale=UI.GetScale()
    local w,h=graphics:GetWidth()/scale,graphics:GetHeight()/scale
    local l=self.gamePanel:GetAbsoluteLayout()
    if l.w<=0 or l.h<=0 then l={x=18,y=18,w=math.max(1,w-36),h=math.max(1,h-36)} end
    local width=self.manualHints and 104 or 48
    local key=table.concat({l.x,l.y,l.w,width},":")
    if self.hintControlLayout~=key then
        self.hintControlLayout=key
        -- 顶部右侧给暂停键留足空间，窄屏上提示按钮不再被遮挡。
        self.hintButton:SetStyle{left=l.x+l.w-96-width,top=l.y+4,width=width,
            height=48,minHeight=48,paddingHorizontal=self.manualHints and 8 or 0,fontSize=16}
        local headingWidth=math.max(120,math.min(l.w*.65,l.w-width-122))
        local gap=headingWidth<370 and 16 or 22
        self.headingPanel:SetStyle{width=headingWidth,gap=gap}
        self.titleLabel:SetStyle{width=math.min(280,headingWidth-64-gap),flexShrink=1}
    end
end

function HUD:_RefreshClockHint()
    if self.cardKind~="clock" or not self.cardValue or not self.clockHintData then return end
    local data=self.clockHintData
    local hint=""
    if not self.manualHints or self.hintsOpen then
        local enabled=self.manualHints or self.tutorialEnabled
        hint=enabled and (data.tutorialHint or "") or ""
        if hint=="" and (enabled or (not self.manualHints and (self.clockAge or 0)<5)) then
            hint="拖动笔，拨动时针"
        end
        if not data.active then hint="先装上笔" end
    end
    SetText(self.cardValue,hint)
    self.cardValue:SetVisible(hint~="")
end

-- A single fixed reading area above the bottom controls. The safe-area layout
-- anchors it, and the taller expanded inventory raises it without hiding items.
function HUD:_LayoutGuidance()
    local scale=UI.GetScale() local w,h=graphics:GetWidth()/scale,graphics:GetHeight()/scale
    local l=self.gamePanel:GetAbsoluteLayout()
    if l.w<=0 or l.h<=0 then l={x=18,y=18,w=math.max(1,w-36),h=math.max(1,h-36)} end
    local width=math.max(120,math.min(560,l.w-144))
    local left=l.x+12+math.max(0,(l.w-144-width)/2)
    local controls=104
    if self.inventoryExpanded then controls=math.max(controls,self.inventoryPanel:GetAbsoluteLayout().h+12,138) end
    local bottom=h-l.y-l.h+controls+12
    -- Put voluntary hints in the free space between the two bottom controls.
    if self.manualHints and self.hintsOpen and not self.inventoryExpanded then
        local bag=self.inventoryPanel:GetAbsoluteLayout()
        local camera=self.cameraControls:GetAbsoluteLayout()
        local startX,endX=bag.x+bag.w+16,camera.x-16
        if bag.w>0 and camera.w>0 and endX-startX>=240 then
            width=math.min(560,endX-startX)
            left=math.max(startX,math.min(l.x+(l.w-width)/2,endX-width))
            bottom=h-l.y-l.h+16
        end
    end
    local guideHeight=GuidanceHeight(self.guideKey or "",width,3)
    local key=table.concat({l.x,l.y,l.h,h,left,width,bottom,guideHeight,self.hintText or "",self.guidanceMessage or ""},":")
    if self.guidanceLayout==key then return end
    self.guidanceLayout=key
    -- 底版比文字大一圈：左右各留 12、上下各留 6 的笔触边距。
    self.guideMarker:SetStyle{left=left-12,bottom=bottom-6,width=width+24,height=guideHeight+12}
    -- 短提示下移，展开行囊时仍保留原来的避让高度。
    local messageBottom=self.inventoryExpanded and bottom or math.max(h-l.y-l.h+16,bottom-40)
    local messageHeight=GuidanceHeight(self.guidanceMessage or "",width,3)
    self.messageMarker:SetStyle{left=left-l.x-12,bottom=messageBottom-(h-l.y-l.h)-6,
        width=width+24,height=messageHeight+12}
    if self.hintPanel then
        local height=GuidanceHeight(self.hintText or "",width,4)
        self.hintPanel:SetStyle{left=left-12,bottom=bottom-6,width=width+24,height=height+12}
        self.hintLabel:SetStyle{width=width,height=height}
    end
end

function HUD:_RefreshGuidance()
    if not self.guideText then return end
    self:_RefreshHintControl()
    self:_RefreshClockHint()
    self:_LayoutGuidance()
    local surface=self.hudLevel>0 and (self.cardKind=="" or self.cardKind=="dialogue")
    local hintsAllowed=not self.manualHints or self.hintsOpen
    local guideAllowed=(self.manualHints and self.hintsOpen) or (not self.manualHints and self.tutorialEnabled)
    local hint=surface and hintsAllowed and not self.busy and self.hintPanel~=nil and (self.hintTime or 0)>0
    local persistent=not self.busy and self.tutorialActive and guideAllowed and (self.guideKey or "")~=""
    -- Action feedback borrows the shared line. Dialogue teaching keeps its own surface.
    local message=self.hudLevel>0 and self.cardKind=="" and not hint and self.guidanceMessage~=""
    local guide=surface and not self.busy and not hint and not message and guideAllowed
        and (self.guideKey or "")~=""
        and (persistent or (not self.manualHints and self.guidanceMessage=="" and not self.thoughtMarker:IsVisible() and ((self.guideAge or 0)%12)<5))
    self.guideMarker:SetVisible(guide)
    self.messageMarker:SetVisible(message)
    if self.hintPanel then self.hintPanel:SetVisible(hint) end
end

function HUD:ShowAchievement(title)
    SetText(self.achievementName,title)
    self.achievementTime=3.2
    self.achievementToast:SetStyle{opacity=1}
    self.achievementToast:SetVisible(true)
end

function HUD:Animate(dt)
    if self.disposed then return end
    if (self.achievementTime or 0)>0 then
        self.achievementTime=math.max(0,self.achievementTime-dt)
        self.achievementToast:SetStyle{opacity=math.min(1,self.achievementTime/.30)}
        self.achievementToast:SetVisible(self.achievementTime>0)
    end
    self.hintTime=math.max(0,(self.hintTime or 0)-dt)
    if self.hintPanel then
        self.hintPanel:SetStyle{opacity=math.min(1,self.hintTime/.5)}
    end
    if not self.menuDragId then
        self.menuDisplayIndex=Style.WheelSettle(self.menuDisplayIndex or 1,self.menuTargetIndex or 1,dt)
        self:_LayoutMenu(self.menuDisplayIndex)
    end
    for _,arc in pairs({self.focusArc,self.cardFocusArc}) do arc:Tick(dt) end
    self.guideAge=(self.guideAge or 0)+dt
    if self.clockLayer then self.clockAge=(self.clockAge or 0)+dt end
    self.thoughtTime=(self.thoughtTime or 0)+dt
    local pickup=self.pickupData
    if pickup then
        pickup.t=pickup.t+math.max(0,dt)
        local scale=UI.GetScale()
        local w,h=graphics:GetWidth()/scale,graphics:GetHeight()/scale
        local bag=self.bagButton and self.bagButton:GetAbsoluteLayout()
        local bx,by=52,h-52
        if bag and bag.w>0 then bx,by=bag.x+bag.w/2,bag.y+bag.h/2 end
        -- 先让玩家看清道具，再沿弧线飞到真正的行囊位置；窗口变化也会跟随。
        local u=math.max(0,math.min(1,(pickup.t-.25)/.85))
        local ease=u*u*(3-2*u)
        local size=64-28*ease
        local x=pickup.x+(bx-pickup.x)*ease
        local y=pickup.y+(by-pickup.y)*ease-math.sin(math.pi*u)*60
        if self.reducedMotion then x,y,size=bx,by,48 end
        self.pickupCarrier:SetStyle{left=x-size/2,top=y-size/2,width=size,height=size,
            opacity=1,borderRadius=size/2}
        self.pickupIcon.props.glyphSize=math.max(24,size*.62)
        local landed=pickup.t>=1.1 or self.reducedMotion
        self.pickupCarrier:SetVisible(not landed)
        local pulse=landed and math.max(0,1-(pickup.t-1.1)/.65) or 0
        if self.reducedMotion then pulse=pickup.t<1.8 and 1 or 0 end
        self.pickupHalo:SetVisible(pulse>0)
        self.pickupHalo:SetStyle{left=bx-31,top=by-31,width=62,height=62,opacity=pulse}
        self.pickupNotice:SetStyle{left=math.max(12,math.min(w-236,bx-24)),
            top=math.max(12,by-94),opacity=math.min(1,math.max(0,(2.8-pickup.t)/.4))}
        self.pickupNotice:SetVisible(true)
        if pickup.t>=2.8 then
            self.pickupCarrier:SetVisible(false) self.pickupHalo:SetVisible(false)
            self.pickupNotice:SetVisible(false) self.pickupData=nil
            if self.pickupQueue and #self.pickupQueue>0 then
                local nextPickup=table.remove(self.pickupQueue,1)
                self:Pickup(nextPickup.id,nextPickup.point)
            end
        end
    end
    local t=self.thoughtData
    if t then
        local age=self.thoughtTime-t.start
        local visible=age>=0 and (t.held or age<t.duration)
        self.thoughtMarker:SetVisible(visible)
        if visible then
            local alpha=t.held and math.min(1,age/.25) or math.min(1,age/.25,(t.duration-age)/.65)
            self.thoughtMarker:SetStyle{opacity=math.max(0,alpha),left=t.x,
                top=t.y-((self.reducedMotion or t.held) and 0 or math.min(age,3)*2)}
        end
    end
    self:_RefreshGuidance()
end
function HUD:ClearHint()
    self.hintTime=0 self.hintText=""
    if self.hintPanel then self.hintPanel:SetVisible(false) end
end
function HUD:ShowHint(text)
    if self.manualHints and not self.hintsOpen then self:ClearHint() return end
    if self.hintPanel then self.hintPanel:Destroy() end
    self.hintText=text or "换一档，再看看。"
    self.hintLabel=UI.Label{text=self.hintText,fontSize=14,fontColor=C.ink,whiteSpace="normal",maxLines=4,
        lineHeight=1.4,textAlign="center",verticalAlign="middle",pointerEvents="none"}
    self.hintPanel=Style.Marker{position="absolute",left=24,bottom=128,pointerEvents="none",zIndex=6,children={self.hintLabel}}
    self.root:AddChild(self.hintPanel)
    self.hintTime=math.max(5,math.min(12,(utf8.len(self.hintText) or 0)*.15))
    self.guidanceLayout=nil self:_RefreshGuidance()
end
function HUD:Pickup(id,point)
    if self.pickupData then
        self.pickupQueue=self.pickupQueue or {}
        self.pickupQueue[#self.pickupQueue+1]={id=id,point=point}
        return
    end
    if not self.pickupCarrier then
        self.pickupIcon=Style.Icon{width="100%",height="100%",glyphSize=40,pointerEvents="none"}
        self.pickupCarrier=UI.Panel{position="absolute",width=64,height=64,borderRadius=32,
            backgroundColor=C.paper,borderWidth=2,borderColor=C.orange,pointerEvents="none",zIndex=10,
            children={self.pickupIcon}}
        self.pickupHalo=UI.Panel{position="absolute",width=62,height=62,borderRadius=31,
            backgroundColor={228,243,238,100},borderWidth=3,borderColor=C.orange,
            pointerEvents="none",zIndex=9,visible=false}
        self.pickupLabel=Text("",15,C.ink)
        self.pickupNotice=UI.Panel{position="absolute",width=224,height=44,borderRadius=12,
            backgroundColor=C.paper,borderWidth=1,borderColor=C.line,padding=10,
            pointerEvents="none",zIndex=10,children={self.pickupLabel}}
        self.root:AddChild(self.pickupHalo)
        self.root:AddChild(self.pickupCarrier)
        self.root:AddChild(self.pickupNotice)
    end
    self.pickupIcon.props.icon=id
    local name=({pen="黑笔",key="钥匙",rod="钓竿",fish="鱼"})[id] or "道具"
    self.pickupLabel:SetText("已收进行囊："..name)
    local scale=UI.GetScale()
    local w,h=graphics:GetWidth()/scale,graphics:GetHeight()/scale
    self.pickupData={id=id,x=math.max(36,math.min(w-36,point.x*w)),
        y=math.max(36,math.min(h-36,point.y*h)),t=0.0}
    self.pickupCarrier:SetStyle{left=self.pickupData.x-32,top=self.pickupData.y-32,width=64,height=64,opacity=1}
    self.pickupCarrier:SetVisible(not self.reducedMotion)
    self.pickupNotice:SetVisible(false)
    print("[近视/拾取] "..name.." 飞入行囊")
end

-- Every inner voice is text only. Open conversations keep their clue readable;
-- map observations retain the brief duration and replay cooldown.
function HUD:Thought(key,text,x,y,held)
    if self.lastClarity~=100 or text=="" then self:ClearThought() return end
    local w,h=graphics:GetWidth()/UI.GetScale(),graphics:GetHeight()/UI.GetScale()
    x=math.max(18,math.min(w-340,x-160)) y=math.max(80,math.min(h-100,y+6))
    if self.thoughtKey~=key then
        self.thoughtKey=key
        local now=self.thoughtTime or 0
        local start=held and now+.15 or math.max(now+.15,self.thoughtNext[key] or 0)
        local duration=math.max(3.4,math.min(5,(utf8.len(text) or 10)*.18+1))
        self.thoughtData={x=x,y=y,start=start,duration=duration,held=held==true}
        self.thoughtNext[key]=start+duration+.8 self.thoughtText:SetText(text)
    elseif self.thoughtData then
        self.thoughtData.x=x self.thoughtData.y=y self.thoughtData.held=held==true
        self.thoughtText:SetText(text)
    end
end
function HUD:ClearThought()
    self.thoughtKey=nil self.thoughtData=nil
    if self.thoughtMarker then self.thoughtMarker:SetVisible(false) end
end

function HUD:HasCard()
    return self.sceneEnding~=nil or self.clockLayer~=nil or self.dialogueRoot~=nil or (self.card ~= nil and self.card:IsOpen())
end

-- Programmatic hide is silent, including replacement/Dispose (no closeCard/cancelNew).
function HUD:HideCard()
    self:ClearThought()
    self:ClearHint() self.inventoryExpanded=false
    if self.sceneEnding then self.sceneEnding:Destroy() self.sceneEnding=nil self.cardKind="" end
    if self.clockLayer then
        if self.cardSlider then self.cardSlider:CancelDrag() end
        self.clockLayer:Destroy() self.clockLayer=nil self.cardSlider=nil self.cardValue=nil self.clockHintData=nil self.cardKind=""
    end
    if self.dialogueRoot then
        self.dialogueRoot:Destroy() self.dialogueRoot=nil
        if self.dialoguePeer then self.dialoguePeer:Destroy() self.dialoguePeer=nil end
        self.dialogueText,self.dialogueThought,self.dialogueImage,self.dialogueAction=nil,nil,nil,nil
        self.dialoguePicture,self.thoughtPanel,self.cardKind,self.dialogueActionId=nil,nil,"",""
        self.pictureKey=""
    end
    local card = self.card
    if not card then return end
    self.card, self.cardKind = nil, ""
    local ownedTrees = card:GetHitTestChildren() or {}
    card:Close()
    -- Modal owns detached Yoga subtrees, which base Widget:Destroy does not traverse.
    for _, tree in ipairs(ownedTrees) do tree:Destroy() end
    card:Destroy()
    self.cardBody, self.cardFooter, self.cardSlider = nil, nil, nil
    self.cardHand, self.cardValue, self.mapDrawing, self.forestButton = nil, nil, nil, nil
    self.cardClaritySlider, self.cardClarityLabel, self.cardFocusArc = nil, nil, nil
    self.dialogueText, self.dialogueThought, self.dialogueImage, self.dialogueAction = nil, nil, nil, nil
    self.dialogueActionId = ""
    self.dialoguePicture, self.thoughtPanel, self.pictureKey = nil, nil, ""
end

function HUD:_Dismiss(callback)
    self:HideCard()
    self:_Call(callback)
end

function HUD:_SyncCardClarity(value)
    if self.cardFocusArc then
        self.cardFocusArc:SetValue(value)
        self.cardFocusArc:SetDisabled(self.busy)
    end
end

function HUD:_CardClarity()
    self.cardFocusArc = Style.FocusArc {height = 280, width = 90,
        onSelect = function(value,released) self:_Call("clarity", value, released) end,
        onCancel = function() self:_Call("cancelGesture") end}
    self.cardFocusArc:SetValue(self.lastClarity)
    return self.cardFocusArc
end

function HUD:_Map(data)
    self.mapDrawing = UI.Panel {width = "100%", height = 166, pointerEvents = "none",
        children = {
            UI.Panel {position = "absolute", left = "4%", top = "13%", width = "51%", height = 118,
                borderRadius = {45, 16, 35, 12}, backgroundColor = {209, 218, 177, 255}},
            UI.Panel {position = "absolute", right = "9%", top = "17%", width = "22%", height = 64,
                rotate = -12, borderRadius = 26, backgroundColor = {225, 215, 179, 255}},
            UI.Panel {position = "absolute", left = "26%", top = "22%", width = "25%", height = 76,
                borderRadius = 30, backgroundColor = {147, 181, 154, 255}},
            UI.Panel {position = "absolute", left = "12%", top = "62%", width = "29%", height = 5,
                backgroundColor = C.paper, rotate = -22},
            UI.Panel {position = "absolute", left = "37%", top = "40%", width = "17%", height = 5,
                backgroundColor = C.paper, rotate = -40},
            UI.Label {text = "海岸", position = "absolute", left = "8%", bottom = 8, fontSize = 11, fontColor = C.ink},
            UI.Label {text = "林间入口", position = "absolute", left = "35%", top = "26%", fontSize = 12, fontColor = C.ink},
            UI.Label {text = "离岸小岛", position = "absolute", right = "6%", top = "60%", fontSize = 11, fontColor = C.ink},
        }}
    local viewport = UI.Panel {width = "100%", height = 166, backgroundColor = C.sea,
        borderRadius = 10, overflow = "hidden", children = {self.mapDrawing}}
    self.cardValue = Text("", 12, C.muted)
    self.forestButton = Button("林间入口", function() self:_Call("cardAction", "forest") end, true)
    local minus = Button("缩小 −", function() self:_Call("zoom", -0.25) end)
    local plus = Button("放大 +", function() self:_Call("zoom", 0.25) end)
    return UI.Panel {width = "100%", gap = 10, children = {viewport,
        self.cardValue,
        UI.Panel {width = "100%", flexDirection = "row", gap = 8,
            justifyContent = "space-between", children = {minus, plus, self.forestButton}}}}
end

---@return Panel
-- Repeated map/clock ShowCard updates in place; never interrupt an active clock drag.
function HUD:_SyncCard(data)
    if self.cardKind == "map" then
        local zoom = math.max(0.5, math.min(4, data.zoom or 1))
        if self.mapDrawing then self.mapDrawing:SetStyle {scale = zoom} end
        SetText(self.cardValue, string.format("地图缩放 %.0f%%", zoom * 100))
        if self.forestButton then self.forestButton:SetDisabled(data.active ~= true) end
    elseif self.cardKind == "clock" and self.cardSlider then
        self.clockHintData={active=data.active==true,tutorialHint=data.tutorialHint or ""}
        if data.clockX then
            local size=math.max(120,data.clockSize or 180)+(self.cardSlider.touchClock and 36 or 0)
            self.cardSlider:SetStyle{left=data.clockX-size/2,top=data.clockY-size/2,width=size,height=size}
            self.cardValue:SetStyle{left=data.clockX-120,top=data.clockY+size/2+24,width=240}
        end
        if not self.cardSlider.state.dragging then
            local disabled = data.active ~= true
            if self.cardSlider.props.disabled ~= disabled then self.cardSlider:SetDisabled(disabled) end
            local angle = math.max(0, math.min(360, data.angle or self.cardSlider:GetValue()))
            self.syncing = true
            self.cardSlider:SetValue(angle)
            self.syncing = false
            if self.cardHand then self.cardHand:SetStyle {rotate = angle} end
        end
        self.cardValue:SetStyle{height=66,whiteSpace="normal"}
        self:_RefreshClockHint()
    end
end

function HUD:_ShowWorldClock(data)
    self.cardKind="clock"
    self.clockAge=0
    self.clockLayer=UI.Panel{position="absolute",left=0,top=0,width="100%",height="100%",pointerEvents="box-none",zIndex=4}
    self.cardSlider=Style.ClockRing{position="absolute",left=0,top=0,width=180,height=180,focusable=true,value=data.angle or 300,
        onTapExit=function() self:_Dismiss("closeCard") end,
        backgroundColor=C.clear,onChange=function(_,angle) self:_Call("clockAngle",angle,false) end,
        onChangeEnd=function(_,angle) self:_Call("clockAngle",angle,true) end,
        onCancel=function() self:_Call("cancelGesture") end}
    self.cardValue=Text("",14,C.ink)
    self.cardValue:SetStyle{position="absolute",width=240,height=36,textAlign="center",pointerEvents="none"}
    local back=Button("返回",function() self:_Dismiss("closeCard") end)
    back:SetStyle{position="absolute",left=24,bottom=24,width=80}
    self.clockLayer:AddChild(self.cardSlider --[[@as Widget]]) self.clockLayer:AddChild(self.cardValue) self.clockLayer:AddChild(back)
    self.root:AddChild(self.clockLayer) self:UpdateCard(data)
end

-- Scene-anchored bubbles share the map's five-band presentation.
function HUD:_ShowSpeech(data)
    self.cardKind="dialogue"
    self.dialogueRoot=Speech {zIndex=4,onClick=function()
        if self.dialogueRoot.active then self:_Call("cardAction",self.dialogueRoot.actionId)
        elseif self.lastClarity~=25 then self:_Dismiss("closeCard") end
    end}
    self.dialoguePeer=Speech {zIndex=4,visible=false,pointerEvents="none"}
    self.root:AddChild(self.dialogueRoot) self.root:AddChild(self.dialoguePeer)
    self:UpdateCard(data)
end

function HUD:_ShowEnding()
    self.cardKind="ending"
    self.endingCaption=Text("花海里，是出发的小船。",18,C.ink)
    self.endingCaption:SetStyle{width=330,height=32,whiteSpace="nowrap"}
    self.endingPauseButton=Button("暂停",function() self:_Call("endingPause") end)
    self.sceneEnding=UI.Panel{position="absolute",right=30,bottom=28,width=330,gap=8,pointerEvents="box-none",zIndex=4,
        children={self.endingCaption,UI.Panel{flexDirection="row",gap=12,children={self.endingPauseButton,
            Button("跳过动画",function() self:_Dismiss("goMenu") end)}}}}
    self.root:AddChild(self.sceneEnding)
    self.gamePanel:SetVisible(false) self.menuPanel:SetVisible(false)
    self.guideMarker:SetVisible(false) self:ClearThought() self:FocusFirst()
end

function HUD:UpdateEnding(phase,paused)
    if not self.sceneEnding then return end
    SetText(self.endingCaption,({"花海里，是出发的小船。","玻璃的边界，渐渐合拢。","海水涌了过来。","又回到了瓶中海。"})[phase] or "")
    self.endingPauseButton:SetText(paused and "继续" or "暂停")
end

---@param data table
function HUD:UpdateCard(data)
    if not self:HasCard() then return end
    if data.clarity~=nil then self.lastClarity=math.max(0,math.min(100,data.clarity)) end
    self:_SyncCardClarity(self.lastClarity) self:_SyncCard(data)
    if self.cardKind~="dialogue" then return end
    local bubble=self.dialogueRoot
    bubble:SetContent(data,self.lastClarity,data.active~=false)
    self.dialogueActionId=bubble.actionId self.dialogueActive=bubble.active
    local scale=UI.GetScale() local w,h=graphics:GetWidth()/scale,graphics:GetHeight()/scale
    local function place(widget,x,y)
        local width,height=widget.bodyWidth,widget.contentHeight
        local left=math.max(16,math.min(w-width-160,x-width/2))
        local top=math.max(18,math.min(h-height-100,y-height-15))
        if top<75 and left<280 then top=76 end
        widget:SetStyle{left=left,top=top}
        return left,top,width,height
    end
    if data.anchorX then
        local _,top,_,height=place(bubble,data.anchorX,data.anchorY)
        bubble:SetVisible(data.visible~=false)
        -- 心声已并入气泡文字，不再使用独立浮层。
        self:ClearThought()
        local peer=self.dialoguePeer
        -- Give the current speaker the foreground; the other NPC remains in the scene.
        peer:SetVisible(false)
    end
end

-- 弹窗种类：map | dialogue | clock | confirm | ending | help（参数见 HUD:ShowCard）。
local achievementShapes = {
    first_voyage={"...x...","..xx...","..xx.x.",".xxx.xx","...x...","xxxxxxx",".xxxxx."},
    read_map={"..x...x",".xxx.xx","xxxxxxx","x.x.x.x","x.x.x.x","xxx.xxx","x...x.."},
    enter_garden={"..x.x..",".xxxxx.","..xxx..","...x...","xx.x.xx",".xxxxx.","...x..."}
}
local function AchievementIcon(id, earned)
    local badge=UI.Panel{width=38,height=38,flexShrink=0,borderRadius=8,
        backgroundColor=earned and {249,225,177,255} or {215,235,228,255}}
    local ink=earned and {151,91,48,255} or {61,113,109,255}
    for y,row in ipairs(achievementShapes[id] or {}) do
        for x=1,#row do
            if row:sub(x,x)=="x" then
                badge:AddChild(UI.Panel{position="absolute",left=5+(x-1)*4,top=5+(y-1)*4,
                    width=4,height=4,backgroundColor=ink})
            end
        end
    end
    return badge
end

function HUD:_ShowAchievements(data)
    local body = UI.Panel {width = "100%", gap = 12}
    local footer = UI.Panel {width = "100%", flexDirection = "row", gap = 8,
        flexWrap = "wrap", justifyContent = "flex-end"}
    self.cardBody, self.cardFooter, self.cardKind = body, footer, "achievements"
    self:_RefreshGuidance()
    local count=0
    for _,a in ipairs(data.list) do if data.unlocked[a.id] then count=count+1 end end
    body:AddChild(Text(string.format("已解锁  %d / %d",count,#data.list),14,C.muted))
    for _,a in ipairs(data.list) do
        local earned=data.unlocked[a.id]
        body:AddChild(UI.Panel{width="100%",paddingVertical=10,paddingHorizontal=15,gap=4,
            borderWidth=1,borderRadius=9,
            borderColor=earned and {199,156,92,160} or {141,185,179,140},
            backgroundColor=earned and {255,246,221,215} or {250,255,251,180},children={
            UI.Panel{width="100%",flexDirection="row",alignItems="center",gap=10,children={
                AchievementIcon(a.id,earned),
                UI.Panel{flexGrow=1,flexShrink=1,gap=3,children={
                    Text(a.title .. (earned and "   ·   已完成" or "   ·   未完成"),18,C.ink),
                    Text(a.detail,14,C.muted)}}}}}})


    end
    footer:AddChild(Dialogs.Action("返回", function() self:_Dismiss("closeCard") end))
    self.card = Dialogs.Create("成就", body, footer, 300, function(modal)
        if self.card ~= modal then return end
        self:_Dismiss("closeCard")
    end)
    self.card:Open()
    self:UpdateCard(data)
    self:FocusFirst()
end

function HUD:ShowCard(kind, data)
    if self.disposed or not self.root then return end
    data = data or {}
    if kind=="help" then self:ShowHint(data.text) return end
    if kind=="inventory" then self.inventoryExpanded=true return end
    if self:HasCard() and self.cardKind == kind and (kind == "map" or kind == "clock" or kind == "dialogue") then
        self:UpdateCard(data)
        return
    end
    self:HideCard()
    if kind=="dialogue" then self:_ShowSpeech(data) self:_RefreshGuidance() return end
    if kind=="clock" then self:_ShowWorldClock(data) self:_RefreshGuidance() return end
    if kind=="ending" then self:_ShowEnding() self:_RefreshGuidance() return end
    if kind=="achievements" then self:_ShowAchievements(data) return end
    local titles = {map = "背面的地图", confirm = "重新启航？", pause = "暂泊片刻", settings = "旅途设置"}
    assert(titles[kind], "Unknown NearSightUI card: " .. tostring(kind))
    local body = UI.Panel {width = "100%", gap = 10, paddingBottom = 4}
    local footer = UI.Panel {width = "100%", flexDirection = "row", gap = 10}
    self.cardBody, self.cardFooter, self.cardKind = body, footer, kind
    self:_RefreshGuidance()
    local bodyHeight = 150
    if kind == "map" then
        bodyHeight = 320
        body:AddChild(self:_Map(data))
        body:AddChild(self:_CardClarity() --[[@as Widget]])
    elseif kind == "confirm" then
        bodyHeight = 200
        body:AddChild(Dialogs.Note("新的航程", "当前旅程的关卡进度和道具将被覆盖。", true))
        body:AddChild(Text("声音、动态效果和引导偏好会保留。", 13, C.muted))
        footer:AddChild(Dialogs.Action("保留进度", function() self:_Dismiss("cancelNew") end))
        footer:AddChild(Dialogs.Action("重新启航", function() self:_Dismiss("confirmNew") end, "danger"))
    elseif kind == "pause" then
        bodyHeight = 168
        local chapter = self.chapterLabel and self.chapterLabel:GetText() or ""
        local name = self.titleLabel and self.titleLabel:GetText() or "当前旅程"
        body:AddChild(Dialogs.Note("旅程 · " .. chapter, name))
        local actions = UI.Panel {width = "100%", flexDirection = "row", gap = 10}
        actions:AddChild(Dialogs.Action("旅途设置", function() self:_Call("settings") end))
        actions:AddChild(Dialogs.Action("返回主菜单", function() self:_Dismiss("goMenu") end))
        body:AddChild(actions)
        footer:AddChild(Dialogs.Action("继续旅程", function() self:_Dismiss("closeCard") end, "primary"))
    elseif kind == "settings" then
        bodyHeight = 430
        if data.tutorialEnabled == nil then data.tutorialEnabled = self.tutorialEnabled end
        if data.bgmVolume == nil then data.bgmVolume = 100 end
        if data.sfxVolume == nil then data.sfxVolume = 100 end
        body:AddChild(Dialogs.Preference("settingTutorial", "新手引导", "在旅程开始时，给一点提示", data.tutorialEnabled, function(enabled)
            data.tutorialEnabled, self.tutorialEnabled = enabled, enabled
            self:_Call("tutorial", enabled)
        end))
        body:AddChild(Dialogs.Preference("settingMotion", "动态效果", "海浪浮动与场景轻摇", not data.reducedMotion, function(enabled)
            data.reducedMotion = not enabled
            self:_Call("motion", enabled)
        end))
        body:AddChild(Dialogs.Preference("settingSound", "静音全部", "关闭后静音音乐与音效", not data.muted, function(enabled)
            data.muted = not enabled
            self:_Call("sound", enabled)
        end))
        body:AddChild(Dialogs.Volume("settingBgm", "背景音乐", "各段旅程的配乐", data.bgmVolume, function(value)
            data.bgmVolume = value
            self:_Call("volume", "bgm", value)
        end))
        body:AddChild(Dialogs.Volume("settingSfx", "音效", "环境声与互动反馈", data.sfxVolume, function(value)
            data.sfxVolume = value
            self:_Call("volume", "sfx", value)
        end))
        body:AddChild(UI.Panel {width = "100%", padding = 12, gap = 5, children = {
            Text("操作指南", 13, C.ink),
            Text("点按行走 · 拖动转向 · 双指缩放\n调焦弧切换清晰度，点物件互动", 12, C.muted),
            Text("键盘：← → 调焦 · E 互动 · Esc 返回", 11, C.muted),
        }})
    end
    if kind == "settings" or kind == "map" then
        footer:AddChild(Dialogs.Action(kind == "settings" and "完成设置" or "返回旅程", function() self:_Dismiss("closeCard") end, "primary"))
    end
    self.card = Dialogs.Create(titles[kind], body, footer, bodyHeight, function(modal)
        if self.card ~= modal then return end
        self:_Dismiss(kind == "confirm" and "cancelNew" or "closeCard")
    end)
    self.card:Open()
    self:UpdateCard(data)
    self:FocusFirst()
end

function HUD:FocusFirst()
    local buttons = self:GetFocusButtons()
    if self.cardFocusArc then
        local index = (100 - self.cardFocusArc:GetValue()) / 25 + 1
        UI.SetFocus(self.cardFocusArc.buttons[index])
        return
    end
    if buttons[1] then UI.SetFocus(buttons[1]) end
end

function HUD:GetFocusButtons()
    local result = {}
    local function visit(widget)
        if not widget or not widget:IsVisible() then return end
        if (widget==self.cardSlider or widget.props.onClick or widget.props.onChange) and not widget.props.disabled and widget.props.focusable then result[#result + 1] = widget end
        for _, child in ipairs(widget:GetChildren()) do visit(child) end
    end
    if self.sceneEnding then visit(self.sceneEnding)
    elseif self.clockLayer then visit(self.clockLayer) visit(self.hintButton) visit(self.gamePanel)
    elseif self.dialogueRoot then visit(self.dialogueRoot) visit(self.hintButton) visit(self.gamePanel)
    elseif self:HasCard() then
        for _, tree in ipairs(self.card:GetHitTestChildren() or {}) do visit(tree) end
    elseif self.menuPanel:IsVisible() then visit(self.menuPanel)
    else visit(self.hintButton) visit(self.gamePanel) end
    return result
end

function HUD:MoveFocus(direction)
    local buttons = self:GetFocusButtons()
    if #buttons == 0 then return end
    local index = 0
    for i, button in ipairs(buttons) do if button == UI.GetFocus() then index = i end end
    UI.SetFocus(buttons[(index - 1 + direction) % #buttons + 1])
end

function HUD:IsFocusHovered()
    local widget = UI.GetHoveredWidget()
    while widget do
        if widget == self.focusArc or widget == self.cardFocusArc then return true end
        widget = widget.parent
    end
    return false
end

function HUD:Dispose()
    if self.disposed then return end
    self:HideCard()
    self.disposed = true
    UI.Shutdown()
    self.root, self.menuPanel, self.gamePanel = nil, nil, nil
    self.menuButtons, self.menuTitles, self.itemButtons, self.gameButtons = {}, {}, {}, {}
    self.callbacks = {}
end

return HUD
