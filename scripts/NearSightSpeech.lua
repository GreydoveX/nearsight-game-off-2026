-- Shared five-band speech bubbles. Artwork uses the same physical pixel pitch as the world.
local UI=require("urhox-libs/UI")
local Style=require("NearSightStyle")
local C=Style.colors
local Speech=UI.Button:Extend("NearSightSpeechBubble")
local function shapes(kind)
    local out={}
    local function rect(x,y,w,h,c) out[#out+1]={x,y,w,h,c} end
    local function oval(x,y,w,h,c) out[#out+1]={x,y,w,h,c,true} end
    local function stroke(x1,y1,x2,y2,width,c)
        out[#out+1]={math.min(x1,x2)-width/2,math.min(y1,y2)-width/2,
            math.abs(x2-x1)+width,math.abs(y2-y1)+width,c,
            segment={x1,y1,x2,y2,width}}
    end
    local leaf={135,157,107,255}
    if kind=="黑笔" then
        -- 深色笔杆、金色笔夹和笔尖，低清晰度下仍保持完整轮廓。
        stroke(29,61,67,19,13,C.ink)
        stroke(58,16,71,28,5,C.orangeHover)
        stroke(67,30,56,41,4,C.orangeHover)
        stroke(29,61,23,67,7,C.muted)
        rect(20,66,5,5,C.ink)
    elseif kind=="随身画本" then
        rect(24,10,52,61,C.muted) rect(30,13,42,54,C.pale)
        rect(34,16,4,48,C.sea) oval(43,25,17,17,C.orangeHover)
    elseif kind=="童年小椅子" then
        local wood={146,99,60,255}
        rect(27,12,8,56,wood) rect(62,12,8,56,wood)
        rect(27,15,43,17,wood) rect(24,44,49,10,wood)
    elseif kind=="花园小花" then
        rect(48,35,6,34,leaf) oval(30,44,20,12,leaf)
        oval(35,18,19,20,C.orangeHover) oval(49,17,19,20,C.orangeHover)
        oval(43,9,18,22,C.orangeHover) oval(43,26,16,15,{233,179,83,255})
    elseif kind=="船头的太阳" then
        oval(58,13,23,23,{232,163,67,255}) rect(25,44,51,12,C.orange)
        stroke(74,49,82,42,9,C.orange) rect(31,55,37,6,C.orange)
        rect(13,65,76,4,C.sea)
    elseif kind:find("林间",1,true) then
        local shade,light,bark={112,135,82,255},{163,179,112,255},{150,95,49,255}
        for _,p in ipairs({{11,23},{58,21},{35,12}}) do
            local x,y=p[1],p[2]
            rect(x+13,y+25,5,24,bark)
            oval(x,y+10,26,24,shade) oval(x+6,y+6,27,24,leaf) oval(x+7,y,20,17,light)
        end
    elseif kind:find("鱼",1,true) then
        oval(17,24,55,32,C.sea) rect(70,20,17,40,C.sea) rect(29,33,5,5,C.ink)
    elseif kind=="cat" or kind:find("猫",1,true) then
        oval(29,26,44,43,C.orangeHover) rect(27,13,14,28,C.orangeHover) rect(61,13,14,28,C.orangeHover)
        rect(38,39,5,6,C.ink) rect(59,39,5,6,C.ink) rect(48,53,7,5,C.paper)
    elseif kind:find("古堡",1,true) then
        rect(8,66,84,7,C.sea) rect(24,29,54,38,leaf)
        for _,x in ipairs({19,43,67}) do rect(x,17,16,48,C.muted) rect(x-2,11,20,10,C.muted) end
        rect(44,48,14,19,C.ink)
    elseif kind:find("酒",1,true) then
        oval(30,12,40,34,C.orange) rect(47,42,6,23,C.ink) rect(33,63,34,6,C.ink)
    elseif kind:find("门",1,true) or kind:find("守卫",1,true) then
        rect(44,10,39,61,C.muted) rect(51,18,25,53,C.ink)
        oval(17,18,18,18,C.orangeHover) rect(13,36,25,33,C.ink) rect(30,37,21,7,C.orange)
        -- A large, thin X needs open wedges between its arms after pixel sampling.
        -- The former overlapping 12-unit squares collapsed into a red block.
        local red={194,55,36,255}
        stroke(27,14,82,66,13,C.cream) stroke(82,14,27,66,13,C.cream)
        stroke(27,14,82,66,6.5,red) stroke(82,14,27,66,6.5,red)
    elseif kind:find("钟",1,true) then
        rect(25,12,50,54,C.muted) rect(31,18,38,42,C.paper) rect(48,23,5,23,C.ink)
    else
        rect(5,65,90,7,C.sea) rect(7,52,40,6,C.orange) rect(12,58,4,15,C.muted) rect(38,58,4,15,C.muted)
        rect(14,30,24,22,C.pale) rect(10,26,32,6,C.ink)
        rect(53,56,36,9,C.orange) rect(68,12,4,44,C.ink) rect(74,19,18,27,C.pale)
    end
    return out
end
local function sample(art,x,y)
    local c
    for _,s in ipairs(art) do
        if x>=s[1] and y>=s[2] and x<s[1]+s[3] and y<s[2]+s[4] then
            local inside=not s[6] or ((x-s[1])/s[3]*2-1)^2+((y-s[2])/s[4]*2-1)^2<=1
            if s.segment then
                local p=s.segment local dx,dy=p[3]-p[1],p[4]-p[2]
                local t=math.max(0,math.min(1,((x-p[1])*dx+(y-p[2])*dy)/(dx*dx+dy*dy)))
                inside=(x-p[1]-t*dx)^2+(y-p[2]-t*dy)^2<=(p[5]/2)^2
            end
            if inside then c=s[5] end
        end
    end
    return c
end
function Speech:Init(props)
    props=props or {} props.text="" props.padding=0 props.borderWidth=0 props.backgroundColor=C.clear
    props.position="absolute" props.width=200 props.height=138
    UI.Button.Init(self,props)
    self.words=Style.Text("",15,C.ink)
    self.wordLines={self.words,Style.Text("",15,C.ink),Style.Text("",15,C.ink),Style.Text("",15,C.ink)}
    self.symbolLabel=Style.Text("",28,C.ink)
    self.symbolLabel:SetStyle{position="absolute",left=8,width=80,top=0,height=64,textAlign="center",verticalAlign="middle",whiteSpace="nowrap",pointerEvents="none"}
    for _,line in ipairs(self.wordLines) do
        line:SetStyle{position="absolute",left=22,width=180,height=24,textAlign="center",verticalAlign="middle",whiteSpace="nowrap"}
        self:AddChild(line)
    end
    self:AddChild(self.symbolLabel)
    self.actionLabel=Style.Text("点击出发 →",14,C.ink)
    self.actionLabel:SetStyle{position="absolute",left=0,width="100%",height=24,textAlign="center",
        verticalAlign="middle",whiteSpace="nowrap",pointerEvents="none",visible=false}
    self:AddChild(self.actionLabel)
    self:SetContent({text=""},100,false)
end
-- Confirm the same actionable picture as a pointer click.
function Speech:OnKeyDown(key)
    if self.active and self:IsVisible() and (key==KEY_RETURN or key==KEY_SPACE) then
        self:OnClick()
        return true
    end
end
function Speech:SetVisible(visible)
    if not visible and UI.GetFocus()==self then UI.ClearFocus() end
    return UI.Button.SetVisible(self,visible)
end
function Speech:Destroy()
    if UI.GetFocus()==self then UI.ClearFocus() end
    UI.Button.Destroy(self)
end
function Speech:SetContent(data,band,active)
    local destination=band==25 and type(data.action)=="string" and data.action~=""
        and type(data.imageText)=="string" and data.imageText~=""
    self.band=band self.active=active==true and destination
    self.props.focusable=self.active
    self.props.accessibleName=self.active and (data.actionText or "出发") or nil
    if not self.active and UI.GetFocus()==self then UI.ClearFocus() end
    self.actionId=self.active and data.action or ""
    self.actionLabel:SetText(data.action=="takePen" and "点击领取黑笔" or "点击出发 →")
    self.actionLabel:SetVisible(self.active)
    self.kind=band==25 and (data.imageText or "") or ""
    if self.kind~=self.artKey then self.art=shapes(self.kind) self.artKey=self.kind end
    -- Thoughts live in the HUD as unframed text, never a second bubble.
    self.bodyTop=0
    -- 心声并入气泡：正文下方灰色小字（心声）；字号更小，气泡按内容增高放宽。
    local hasThought=band>=50 and type(data.thought)=="string" and data.thought~=""
    local thoughtText=hasThought and ("（"..data.thought.."）") or ""
    local longest=0
    for line in (data.text or ""):gmatch("[^\n]+") do longest=math.max(longest,utf8.len(line) or 0) end
    if hasThought then longest=math.max(longest,math.ceil((utf8.len(thoughtText) or 0)*13/18)) end
    self.bodyWidth=band==0 and 96 or band==25 and 156 or math.max(112,math.min(216,longest*18+52))
    self.bodyHeight=band==0 and 64 or band==25 and 128 or math.max(88,math.ceil(self.bodyWidth*.68))
    -- Reserve the external label's space while a destination is settling, so
    -- releasing a gesture never makes the picture jump to a different position.
    self.contentHeight=self.bodyTop+self.bodyHeight+(destination and 40 or 14)
    local signature=band..":"..(data.text or "")..":"..(data.symbol or "")..":"
        ..tostring(destination)..":"..tostring(hasThought)
    if signature~=self.contentKey then
        self.contentKey=signature
        self:SetStyle{width=self.bodyWidth,height=self.contentHeight}
        self.actionLabel:SetStyle{top=self.bodyTop+self.bodyHeight+13}
        local maxChars=math.max(1,math.floor((self.bodyWidth-52)/18))
        local maxCharsThought=math.max(1,math.floor((self.bodyWidth-40)/16))
        local lines={""} local chars=0
        for _,code in utf8.codes(data.text or "") do
            if code==10 then lines[#lines+1]="" chars=0
            else
                if chars>=maxChars then lines[#lines+1]="" chars=0 end
                lines[#lines]=lines[#lines]..utf8.char(code) chars=chars+1
            end
        end
        local n=math.min(3,#lines)
        -- 心声以更小字号拆行，行高 20；正文与心声合计不超过 4 行。
        local thoughtLines=0
        if hasThought then
            lines[#lines+1]=""
            local tChars=0
            for _,code in utf8.codes(thoughtText) do
                if tChars>=maxCharsThought then lines[#lines+1]="" tChars=0 end
                lines[#lines]=lines[#lines]..utf8.char(code) tChars=tChars+1
            end
            thoughtLines=math.min(4-n,#lines-n)
        end
        -- 气泡高度 = 正文行×23 + 心声行×20 + 余量，至少保持原比例下限。
        self.bodyHeight=math.max(self.bodyHeight,n*23+thoughtLines*20+34)
        self.contentHeight=self.bodyTop+self.bodyHeight+(destination and 40 or 14)
        local topStart=(self.bodyHeight-n*23-thoughtLines*20)/2
        for i,line in ipairs(self.wordLines) do
            local content=lines[i] or ""
            local isThought=hasThought and i>n
            line:SetText(content) line:SetVisible(band>=50 and i<=n+thoughtLines)
            line:SetStyle{left=16,width=self.bodyWidth-32,
                top=isThought and (topStart+n*23+(i-n-1)*20) or (topStart+(i-1)*23),
                height=isThought and 20 or 23,fontSize=isThought and 13 or 15,
                fontColor=isThought and {88,118,122,255} or C.ink}
        end
        self.symbolLabel:SetText(band==0 and (data.symbol or "……") or "")
        self.symbolLabel:SetVisible(band==0)
    end
end
function Speech:Render(vg)
    local l=self:GetAbsoluteLayout() local cy=l.y+self.bodyTop+self.bodyHeight/2
    local function ellipse(x,y,rx,ry,fill,border)
        nvgBeginPath(vg) nvgEllipse(vg,x,y,rx,ry)
        nvgFillColor(vg,nvgRGBA(fill[1],fill[2],fill[3],fill[4] or 255)) nvgFill(vg)
        if border then nvgStrokeWidth(vg,1) nvgStrokeColor(vg,nvgRGBA(border[1],border[2],border[3],130)) nvgStroke(vg) end
    end
    local pressed=self.active and self.state.pressed
    local highlighted=self.active and (pressed or self.state.hovered or UI.GetFocus()==self)
    -- Static highlight and pressed fill remain legible with reduced motion.
    ellipse(l.x+l.w/2,cy,l.w/2-1,self.bodyHeight/2,pressed and C.paper or C.cream,
        highlighted and C.orange or nil)
    ellipse(l.x+l.w*.32,l.y+self.bodyTop+self.bodyHeight+5,3,3,C.cream)
    if self.kind=="" then return end
    local scale=UI.GetScale() local budget=math.min(1,1920/graphics:GetWidth(),1080/graphics:GetHeight())
    local cell=2^(4*(1-self.band/100))/budget/scale
    self.pixelPitch=cell
    nvgSave(vg) nvgShapeAntiAlias(vg,0)
    local aw=l.w-32 local ah=self.bodyHeight-24 local x0=l.x+16 local y0=l.y+self.bodyTop+12
    for y=0,math.ceil(ah/cell)-1 do for x=0,math.ceil(aw/cell)-1 do
        local color=sample(self.art,(x+.5)*cell/aw*100,(y+.5)*cell/ah*80)
        if color then
            nvgBeginPath(vg) nvgRect(vg,x0+x*cell,y0+y*cell,math.min(cell,aw-x*cell),math.min(cell,ah-y*cell))
            nvgFillColor(vg,nvgRGBA(color[1],color[2],color[3],255)) nvgFill(vg)
        end
    end end
    nvgRestore(vg)
end
return Speech
