-- State-derived guidance. This module never changes puzzle rules or performs actions.
local Tutorial={}
Tutorial.__index=Tutorial
function Tutorial.New()
    return setmetatable({key="",elapsed=0,text="",requested=false},Tutorial)
end
function Tutorial:Reset()
    self.key,self.elapsed,self.text,self.requested="",0,"",false
end
-- Context is supplied after world updates; only genuine state changes advance a step.
---@param c any
local function step(c)
    local f=c.flags
    if c.level==1 then
        if f.mapOpened then
            if c.clarity==25 then return "map-picture","点击气泡里的林间图片，出发。","点头顶气泡里的图片，就能前往林间。" end
            return "map-picture-focus",c.clarity==0 and "稍微调清楚，回到25%。" or "试试调到25%，看看气泡里的变化。","点右侧25%刻度，再点击林间图片。"
        end
        if c.clarity<100 then return "map-clear","先把右侧清晰度调到100%，看清地图。","点右侧最清楚的一档：100%。" end
        if c.zoom<1.45 then return "map-zoom","放大一点，看看地图上的图案。","点右下角＋，或向上滚动鼠标滚轮。" end
        if not c.mapReady then return "map-loading","地图正在展开，稍等片刻。",nil,true end
        if c.mapReason=="holding" then return "map-stop","停下脚步，小船长会重新展开地图。",nil,true end
        if c.mapReason=="back" then return "map-front","看看地图有图案的一面。","拖动场景转动视角，让地图正面朝向你。" end
        if c.mapReason=="occluded" then return "map-expose","再露出一点地图，就能看懂了。","再转一点，露出约四分之三就够了。" end
        if not c.mapReadable then return "map-frame","让大部分地图留在画面里。","稍微缩小或转动，保留四分之三的地图。" end
        return "map-release","松开操作，看看小船长的气泡。","地图已经露够了，松开操作即可。"
    elseif c.level==2 then
        if f.gateOpened then return "gate-exit","点门后的地面，走过去吧。","门已经开了，点击门后的出口。" end
        if f.keyCollected or c.hasKey then
            if c.selected=="key" then return "key-use","点击木门，用钥匙开锁。","整扇木门都可以点，不必对准小锁孔。" end
            return "key-select","点一下左下角行囊里的钥匙。","先选中钥匙，再点击木门。"
        end
        if not c.walkLearned then return "walk","点击前方地面，小船长会走过去。","点击是走路，拖动是转视角；先点脚边的草地。" end
        if c.clarity<75 then return "key-clear","调清楚一些，看看草丛里的细节。","把右侧清晰度调到75%或100%，再找钥匙。" end
        if not c.keyVisible then return "key-search","换个角度，看看草后面。","拖动场景，转到草丛侧后方找钥匙。" end
        return "key-pickup","点击草丛旁的钥匙，把它收好。","点击钥匙后，小船长会走近拾取。"
    elseif c.level==3 then
        if not f.inside then return "tavern-enter","找到侧门，进去听听他们在聊什么。",c.doorVisible and "点击侧门，小船长会走近并进入。" or "拖动场景，找房屋侧面的木门。" end
        if c.tavernReveal<1 then return "tavern-loading","走进酒馆，稍等片刻。",nil,true end
        if c.speaker~="patron" or c.card~="dialogue" then
            return "tavern-talk",c.speaker=="patronB" and "问问另一位青衣酒客准备去哪儿。" or "问问青衣酒客准备去哪儿。","点击青衣酒客，听听他要去的地方。"
        end
        if c.speakerVisible==false then return "tavern-view","转回酒客这边，看看他的气泡。","拖动场景，让青衣酒客和气泡重新出现在画面里。" end
        if c.clarity==25 then return "tavern-picture","点击气泡里的港口图片，继续旅行。","只有表示去向、标着“点击出发”的图片可以出发。" end
        return "tavern-focus",c.clarity==0 and "稍微调清楚，回到25%。" or "还记得林间那张图片吗？试试调低清晰度。","调到25%，再点击港口图片。"
    elseif c.level==4 then
        if not f.penMounted and not c.hasPen then
            if c.card~="dialogue" or c.speaker~="daughterHarbor" then
                return "pen-talk","和台阶旁的小满聊聊。","点击蓝衣服、背挎包的小满。"
            end
            if c.clarity~=25 then return "pen-picture","调到25%，看看小满的图片。","把清晰度调到25%，笔会出现在气泡里。" end
            return "pen-take","点击气泡里的黑笔，把它收好。","点击黑笔图片，笔就会进入行囊。"
        end
        if not f.penMounted then return "clock-pen",c.selected=="pen" and "点击钟心，装上黑笔。" or "选中行囊里的黑笔，看看大钟。","选中黑笔，再点击缺少时针的大钟。" end
        if not f.departureUnlocked then
            local distance=math.abs(((f.hourAngle or 300)-90+180)%360-180)
            if distance<=7 then
                return "clock-focus",c.clarity==25 and "时间对了，松开操作看看。" or "时间对了，调到25%再看看。","保持现在的时针，调到25%后松手。"
            end
            return "clock-hand","拖动黑笔，拨动时针。","看牌上的15:00：调到25%，把笔拨到3点后松手。"
        end
        return "clock-boat","船在等你，去码头看看。","点击码头的小船，再点气泡里的目的地。"
    elseif c.level==5 then
        return "bridge-cross","沿石桥走向对岸。","点击桥面或对岸，小船长会沿桥走过去。"
    elseif c.level==6 then
        if f.gateOpened then return "castle-exit","门开了，走进去吧。","点击城门后的出口。" end
        if c.hasFish then return "cat-feed",c.selected=="fish" and "点击小猫，把鱼喂给它。" or "选中行囊里的鱼，喂给小猫。","先选鱼，再点猫；它吃饱后会自己走向守卫。" end
        if f.rodOwned then return "cat-fish","到湖边，试试钓竿。","点击湖中的鱼影，小船长会走到安全岸边钓鱼。" end
        return "cat-need","和守卫、小猫聊聊，听听他们的需要。","100%留意守卫的心声，25%看看猫的图像；钓竿就在岸边。"
    elseif c.level==7 then
        if c.playerX>2 then return "lilies-exit","岸边的小船在等你。","点击右岸的小帆船，前往小镇。" end
        return "lilies",c.linked and "点荷叶或对岸，走过去。" or "看看叶片之间的水隙。","调到0%或25%，松手，再点荷叶或对岸。"
    elseif c.level==8 then
        if c.portalReady then return "easel-enter","画面接上了，走到画前看看。","0%或25%时，点击画里的门。" end
        if c.easelSelected then return "easel-place","点击场景中的落点，移动画架。","选择空地；移动完成会自动退出选择。" end
        if c.easelMenu then return "easel-choice","选择向左旋转、向右旋转或移动画架。","先在空处转向，再移动到门洞前；画面朝外。" end
        return "easel-menu","点击画架，选择想做的动作。","点画架→移动画架→点落点；再调低清晰度观察。"
    elseif c.level==9 then
        if not f.greenhouseEntered then return "flowers-enter","从正面有台阶的门洞，走进温室。" end
        if (f.flowerCycles or 0)<3 then
            if f.flowerWilted then return "flowers-bloom","把视线调清楚，看花慢慢盛开。","调到75%或100%后松手，等花重新盛开。" end
            return "flowers-wilt","调低清晰度，看看花朵的变化。","调到0%或25%后松手，等花完全垂下。"
        end
        if c.flowerMapReady then return "flowers-boat","花海像出发的小船，点击看看。" end
        if c.zoom>.90 then return "flowers-wide","退远一点，看看整片花海的形状。" end
        if c.clarity~=25 then return "flowers-focus","调到25%，看看花海里的小船。" end
        return "flowers-release","松开操作，看看花海里的小船。"
    end
    return "","",""
end
---@param c any
function Tutorial:Update(c,dt)
    local key,base,help,loading=step(c)
    if key~=self.key then self.key,self.elapsed,self.requested=key,0,false end
    self.base,self.help,self.loading=base,help or base,loading
    -- Reading has a small grace period; pauses, gestures, loading and actions do not count.
    if not c.frozen and not loading and c.enabled then self.elapsed=self.elapsed+dt end
    local age=self.elapsed-(c.card=="dialogue" and 5 or 0)
    self.text=(self.requested or age>=30) and self.help or base
    if age>=15 and age<30 and not self.requested then
        if key=="map-zoom" then self.text="用右下角＋，把地图放大一点。"
        elseif key=="key-search" then self.text="试着转动视角，看看草丛侧后方。"
        elseif key=="tavern-focus" then self.text="拨动右侧清晰度，看看对话里的图像。"
        elseif key=="tavern-enter" then self.text="转动视角，找找房屋侧面的木门。"
        elseif key=="clock-hand" then self.text="看看牌子上小船旁的出发时间。"
        elseif key=="cat-need" then self.text="先听听他们的话，再换一档看看。"
        elseif key=="lilies" and not c.linked then self.text="调低一些，看看叶片间的水隙。"
        else self.text=base end
    end
    return c.enabled and self.text or ""
end
function Tutorial:Help()
    self.requested=true self.text=self.help or self.base or ""
    return self.text
end
return Tutorial
