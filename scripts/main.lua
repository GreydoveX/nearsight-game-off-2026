-- 《近视》v0.28：瓶中船的故事布景；港口→荷塘→石桥→古堡→画园→温室。
-- 世界、界面、存档规则分离；所有任务变更先提交逻辑，再播放反馈。
local UI = require("urhox-libs/UI")
local World = require("NearSightWorld")
local HUD = require("NearSightUI")
local State = require("NearSightState")
local Render = require("NearSightRender")
local Feedback = require("NearSightFeedback")
local AudioEvents = require("NearSightAudioEvents")
---@type any
local audioEvents
local Garden = require("NearSightGarden")
local Ending = require("NearSightEnding")
local Tutorial = require("NearSightTutorial")
local tutorial = Tutorial.New()
local UpdateTutorial
local RefreshHUD
---@type any
local feedback

local game = {
    level = 0, clarity = 75, released = true, stable = 0,
    menuIndex = 1, menuActive = false, menuTimer = 0,
    busy = "", actionTime = 0, selectedItem = "", message = "",
    card = "", speaker = "", cardBand = -1, uiTimer = 0,
    zoom = 1,
    pointerDown = false, pointerId = -1, dragged = false,
    pointerX = 0, pointerY = 0, lastX = 0, lastY = 0,
    snapTimer = 0, clockReleased = true, linkLogged = false,
    path = {}, pathIndex = 1, pending = "", nearest = "",
    resume = false, autoplay = false, autoStep = 0, autoTimer = 0,
    motherLine = 0,
}
---@type table
local world = {}
---@type table
local hud = {}
---@type table
local state = {}
---@type table
local render = {}

local LEVELS = {
    { "背面的地图", "露出约四分之三的地图，等气泡出现，再调成图片点击出发。" },
    { "草丛里的钥匙", "高清寻找钥匙，选中钥匙打开门锁，再走过栅栏。" },
    { "小镇酒馆", "进入酒馆，与酒客交谈；试试把文字调成图片。" },
    { "午后三点", "读发船时间，把随身黑笔装进缺失时针的大钟。" },
    { "通往古堡", "沿石桥走向古堡庭院。" },
    { "守卫与小猫", "理解守卫与小猫的需要，找到进入古堡的方法。" },
    { "荷叶之间", "让分开的叶子，连成一条路。" },
    { "画中的门", "推一推，转一转，让画面接上门洞。" },
    { "温室花海", "花开花落，花海中浮现出发时的小船。" },
}
local HINTS = {
    "把右侧清晰度调到100%，拖动空白处转到地图正面，用滚轮或右下角＋放大。露出四分之三后松手，气泡会自动出现；再调到25%，点林间图片出发。",
    "转到草丛侧后方，75%或100%找钥匙；选中行囊里的钥匙，再点木门。",
    "转动视角找到侧门，沿两段楼梯进入。与酒客甲交谈，再调到25%。",
    "牌子写着15:00。选中黑笔点钟心；25%下拖动黑笔到3点（90°），松手保持。",
    "点击桥面或对岸，沿完整的石桥走进庭院。",
    "100%听守卫心声，25%理解猫的鱼图。拾钓竿→湖边钓鱼→选鱼喂猫→走进城门。",
    "0%或25%时，荷叶之间连起小径。松手后点荷叶或对岸，再走到小径。",
    "点画架，选择“移动画架”，再点场景里的落点；选择“向左旋转”或“向右旋转”可转向。推完自动结束选择。移到门洞前、画面朝外，再调低清晰度。",
    "从正面的门洞走进温室。0%或25%观察花落，75%或100%观察花开，50%暂停；完整经历三次后，缩小到远景、调到25%，观察花海。",
}

local function UsesManualHints()
    return game.level >= 4
end

local function GuideEnabled()
    if UsesManualHints() then return state.data.lateHintsEnabled == true end
    return state.data.tutorialEnabled ~= false
end

local function Tell(text, hint)
    game.message, game.messageHint = text, hint
    game.messageTime = 5
    print("[近视/流程] " .. text .. (hint or ""))
end

local function Flags()
    return state:Level(game.level)
end

local function Save()
    if game.level == 0 then return end
    state.data.currentLevel = game.level
    state.data.clarity = State.Snap(game.clarity)
    -- 结尾是瓶中船的回望，不是新关卡；仍保存温室的安全点与镜头。
    if not game.storyEnding then
        state.data.cameraPose = { yaw = world.clockView and world.clockView.yaw or world:GetYaw(), zoom = game.zoom, facing = world.player and world.player.rotation.yawAngle }
        if game.busy ~= "lilies" then
            local p = world:GetPlayerPosition()
            state.data.lastSafePoint = { x = p.x, y = p.y, z = p.z }
        end
    end
    return state:Save()
end

local function HideCard()
    hud:HideCard()
    if world.LeaveClock then world:LeaveClock() end
    game.card, game.speaker, game.cardBand = "", "", -1
    game.clockReleased = true
end

-- Opening focus keeps three visible steps without reducing the bottle to a few pixels.
local function SceneClarity()
    return game.level == 0 and math.max(25,game.clarity) or game.clarity
end
local function SetClarity(value, released)
    if game.busy ~= "" or game.storyEnding then return end
    local fromClarity=game.clarityDragging and game.clarityBeforeDrag or game.clarity
    if not released and not game.clarityDragging then game.clarityBeforeDrag = game.clarity end
    game.clarityDragging = not released
    local nextClarity=State.Snap(value)
    if feedback then
        if nextClarity~=fromClarity then feedback:Focus(nextClarity,released)
        else feedback:CancelFocus(nextClarity) end
    end
    game.clarity = nextClarity
    game.released = released
    game.stable, game.snapTimer = 0, 0
    render:SetClarity(SceneClarity())
end

local function CancelGesture()
    if hud.CancelGestures then hud:CancelGestures() end
    if game.clarityDragging then
        game.clarity = State.Snap(game.clarityBeforeDrag or game.clarity)
        render:SetClarity(game.clarity)
    end
    if not game.clockReleased and game.level == 4 then
        Flags().hourAngle = game.clockBeforeDrag or 300
        world:SetHourAngle(Flags().hourAngle)
    end
    game.clarityDragging, game.keyboardClarity = false, false
    game.released, game.clockReleased, game.pointerDown = true, true, false
    game.menuActive, game.menuTimer = false, 0
    game.stable, game.snapTimer = 0, 0
    if feedback then feedback:CancelFocus(game.clarity) end
end

local function Rotate(delta)
    if game.busy ~= "" or game.level == 0 or game.card == "clock" then return end
    world:SetYaw(world:GetYaw() + delta)
    game.stable = 0
end

local function Zoom(delta)
    if game.card=="clock" then return end
    if game.busy ~= "" or game.level == 0 then return end
    game.zoom = math.max(0.75, math.min(1.9, game.zoom + delta))
    world:SetViewSize((world.baseOrthoSize or 17) / game.zoom)
    game.stable = 0
end

local function SetFlag(id, value)
    Flags()[id] = value
    world:SetFlag(id, value)
end

local function SyncTavernPresence(immediate)
    if game.level ~= 3 then return end
    local f = Flags()
    local inside = world:IsInsideTavern()
    local changed = f.inside ~= inside
    f.inside = inside
    world:SetFlag("inside", inside)
    if inside and not f.tavernEntered then
        f.tavernEntered = true
        Tell("走进酒馆。","点酒客甲，听听他们准备去哪儿。")
    end
    if immediate then world:SyncTavernReveal(true) end
    if changed then Save() end
end

local function ShowStoryEnding()
    Save()
    HideCard()
    game.storyEnding, game.card = true, "ending"
    game.endingPaused=false
    game.path, game.pending, game.busy = {}, "", ""
    Ending.Begin(world,game.clarity)
    feedback:BeginEnding()
    hud.callbacks.endingPause=function() game.endingPaused=not game.endingPaused end
    hud:UpdateMapBubble(false,Vector3.ZERO,{},game.clarity,false)
    hud:UpdateEasel(false,Vector3.ZERO)
    hud:ShowCard("ending",{})
end

local function EnterLevel(level, restoring)
    local resumeLevel = restoring and state:ResumeLevel(level) or level
    if resumeLevel ~= level then
        game.clarity=state.data.clarity level,restoring=resumeLevel,false
    end
    -- 地图改版只重置旧安全点和镜头；道具、机关与章节进度继续使用原存档。
    local restorePose = restoring and state.data.layoutVersion == 19
    HideCard()
    Ending.Clear(world)
    game.storyEnding = false
    game.level = level
    tutorial:Reset()
    game.tutorialDt,game.walkLessonDistance=0,0
    game.tutorialGuide,game.tutorialKey="",""
    game.busy, game.actionTime = "", 0
    game.path, game.pending, game.pathIndex = {}, "", 1
    game.cardBand, game.stable = -1, 0
    game.pointerDown = false
    game.motherLine = 0
    game.released, game.clockReleased = true, true
    game.selectedItem, game.nearest = "", ""
    game.zoom = restorePose and (state.data.cameraPose.zoom or 1) or 1
    game.clarity = State.Snap(restoring and state.data.clarity or game.clarity)
    if level == 0 then
        game.clarity, game.zoom, game.menuIndex = 75, 1, 1
        game.menuActive, game.menuTimer = false, 0
        world:Load(0, {})
        game.message, game.messageTime = "", 0
    else
        state:SetLevel(level)
        local flags = Flags()
        state:Repair()
        world:Load(level, flags)
        if level>=7 then Garden.Sync(world,flags,game.clarity,game.zoom,0,true) end
        world:SetViewSize((world.baseOrthoSize or 17) / game.zoom)
        if restorePose then
            local p = state.data.lastSafePoint --[[@as {x:number,y:number,z:number}]]
            if p and world:IsWalkable(p.x, p.z) then world:SetPlayer(Vector3(p.x, p.y, p.z)) end
            if state.data.cameraPose.facing then world.player.rotation=Quaternion(0,state.data.cameraPose.facing,0) end
            world:SetYaw(state.data.cameraPose.yaw or world:GetYaw())
        end
        SyncTavernPresence(true)
        state.data.layoutVersion = 19
        if level == 4 then world:SetHourAngle(flags.hourAngle or 300) end
        game.message, game.messageTime = "", 0
        Save()
    end
    render:SetClarity(SceneClarity())
    render:Resize()
    feedback:Scene(level)
    audioEvents:Reset(game,world,state)
    -- 成就系统已屏蔽：不再解锁里程碑，也不弹提示。
    if level==9 and Flags().chapterComplete then ShowStoryEnding() end
    print(string.format("[近视/关卡] L%d 已加载，恢复=%s", level, tostring(restoring == true)))
end

local function BeginVoyage(continuing)
    game.menuActive = false
    if continuing then
        if not state.hasSave then Tell("还没有本版的有效进度，请选择开始游戏。") return end
        game.resume = true
    else
        state:Reset()
        game.resume = false
    end
    game.busy, game.actionTime = "sailing", 0
    feedback:Play("boat_release")
    Tell("瓶壁退去，水面接通。我们出发吧。")
end

local function ChooseMenu(index, released)
    if game.busy ~= "" or game.level ~= 0 then return end
    game.menuIndex = math.max(1, math.min(4, index))
    game.clarity = ({ 75, 50, 0, 0 })[game.menuIndex]
    game.menuActive, game.released, game.menuTimer = true, released, 0
    game.stable = 0
    render:SetClarity(SceneClarity())
end

-- Selecting a wheel entry never launches a voyage; only an explicit activation does.
-- 成就入口已屏蔽；index 3=开始游戏，index 4=继续游戏。
local function ActivateMenu(index)
    if game.level ~= 0 or game.busy ~= "" or game.card ~= "" then return end
    ChooseMenu(index, true)
    if index == 4 then BeginVoyage(true)
    elseif index == 3 then
        if state.hasSave then game.card = "confirm" hud:ShowCard("confirm", {})
        else BeginVoyage(false) end
    end
end

local function CanPause()
    return game.level > 0 and not game.storyEnding and (game.busy == "" or game.busy == "cat")
end

local function OpenUtility(kind)
    if kind == "pause" and not CanPause() then return end
    -- The cat's long journey can be paused without reopening other busy actions.
    local pausedSettings = kind == "settings" and game.card == "pause"
    if game.busy ~= "" and not (CanPause() and (kind == "pause" or pausedSettings)) then return end
    if kind=="help" then
        if UsesManualHints() then
            if game.storyEnding or (game.card~="" and game.card~="clock" and game.card~="dialogue") then return end
            state.data.lateHintsEnabled = not state.data.lateHintsEnabled
            tutorial:Reset()
            state:SavePreferences()
            RefreshHUD()
            return
        end
        if UpdateTutorial then UpdateTutorial(0) end
        local hint=tutorial:Help()
        hud:ShowHint(hint~="" and hint or HINTS[game.level] or "换一档，再看看。") return
    end
    if kind=="inventory" then
        local expanded=hud.inventoryExpanded==true
        CancelGesture() HideCard() hud.inventoryExpanded=not expanded
        return
    end
    local back = kind == "settings" and game.card == "pause" and "pause" or ""
    CancelGesture()
    HideCard()
    game.utilityReturn, game.card = back, kind
    feedback:Play("ui_accept")
    hud:ShowCard(kind, {text = HINTS[game.level], reducedMotion = state.data.reducedMotion == true,muted=state.data.muted==true,
        tutorialEnabled=state.data.tutorialEnabled~=false,
        bgmVolume=state.data.bgmVolume or 100, sfxVolume=state.data.sfxVolume or 100,
        items = state:Inventory(), selectedItem = game.selectedItem})
end

local function CloseOverlay()
    feedback:Play("ui_back")
    if game.storyEnding then Save() EnterLevel(0,false) return end
    local back = game.utilityReturn
    game.utilityReturn = ""
    CancelGesture()
    HideCard()
    if back == "pause" then OpenUtility("pause") else hud:FocusFirst() end
end

local function Visible(hotspot)
    if not hotspot.node or not hotspot.node.enabled then return false end
    local p = world.camera:WorldToScreenPoint(hotspot.position)
    if p.x < 0 or p.x > 1 or p.y < 0 or p.y > 1 then return false end
    -- 从相机向目标发射渲染射线，避免墙后存在看不见的互动入口。
    local screenRay = world.camera:GetScreenRay(p.x, p.y) --[[@as Ray]]
    local origin = screenRay.origin
    local delta = hotspot.position - origin --[[@as Vector3]]
    local distance = delta:Length()
    if distance < 0.01 then return true end
    local hits = world.scene:GetComponent("Octree"):Raycast(
        Ray(origin, delta:Normalized()), RAY_TRIANGLE, distance, DRAWABLE_GEOMETRY)
    for _, hit in ipairs(hits) do
        if hit.drawable and hit.distance < distance - (hotspot.id=="key" and .06 or .85) then
            local node = hit.drawable.node
            local traveller,transparent = false,false
            while node do
                if node == hotspot.node then return true end
                if node == world.player then traveller = true break end
                if game.level==9 and world.garden and node==world.garden.glass then transparent=true break end
                node = node.parent
            end
            -- 自动走近时主角可能挡在物件前；不能让自身遮挡令已到达的互动失效。
            -- Seeing through a greenhouse pane does not remove its physical collision.
            if not traveller and not transparent then return false end
        end
    end
    return true
end

local function Hotspot(id)
    for _, h in ipairs(world.hotspots) do
        if h.id == id then return h end
    end
    return nil
end

local function Allowed(h)
    if not h then return false end
    local f = Flags()
    if game.level == 1 then
        if h.id == "forest" then return f.mapOpened == true end
        if h.id == "map" then
            return world:MapDestinationReady(game.zoom,game.clarity)
        end
    elseif game.level == 2 then
        if h.id == "key" then return not f.keyCollected and State.Snap(game.clarity) >= 75 end
    elseif game.level == 3 then
        if h.id == "tavernDoor" then return not f.inside end
        if h.id == "patron" or h.id == "patronB" or h.id == "picture" then return f.inside == true and (world.tavernReveal or 0) >= 1 end
    elseif game.level == 6 then
        if h.id == "rod" then return not f.rodOwned end
    elseif game.level==8 then
        if h.family then return not world.garden.selected end
        if h.id=="easel" then return not world.garden.portalReady end
        if h.id:match("^easelSpot") then return world.garden.selected and tonumber(h.id:match("(%d)$"))~=f.easelSlot end
        if h.id=="portal" then return world.garden.portalReady end
    elseif game.level==9 and h.id=="flowerMap" then return world.garden.mapReady
    end
    return true
end

-- Sample existing game truth; teaching never opens a gate or grants an item.
UpdateTutorial=function(dt)
    local f=game.level>0 and Flags() or {}
    local garden=world.garden or {}
    local function seen(id) local h=Hotspot(id) return h~=nil and Visible(h) end
    game.tutorialGuide=tutorial:Update({level=game.level,flags=f,clarity=game.clarity,zoom=game.zoom,
        mapReady=world.mapReady,mapReason=world.mapReadinessReason,mapReadable=world.mapReadinessReason=="ready",
        selected=game.selectedItem,hasPen=state:Has("pen"),hasKey=state:Has("key"),hasFish=state:Has("fish"),
        walkLearned=state.data.tutorialLearned and state.data.tutorialLearned.walk,
        keyVisible=game.level==2 and not f.keyCollected and seen("key"),
        doorVisible=game.level==3 and not f.inside and seen("tavernDoor"),
        tavernReveal=world.tavernReveal or 0,speaker=game.speaker,card=game.card,
        speakerVisible=game.level==3 and game.speaker=="patron" and seen("patron"),
        playerX=world:GetPlayerPosition().x,linked=garden.linked,portalReady=garden.portalReady,
        easelSelected=garden.selected,easelMenu=garden.menuOpen,flowerMapReady=garden.mapReady,enabled=GuideEnabled(),
        frozen=game.busy~="" or (game.card~="" and game.card~="dialogue" and game.card~="clock")
            or game.pointerDown or not game.released or not game.clockReleased or game.clarityDragging
            or game.stable<.25 or (game.level==1 and not world.mapReady) or game.pathIndex<=#game.path,
    },dt)
    game.tutorialKey=tutorial.key
end

-- Observation itself opens the first conversation; no tiny map-marker click is required.
local function ObserveFirstMap()
    if game.level~=1 or Flags().mapOpened or game.card~="" or game.busy~="" then return end
    if not game.released or game.clarityDragging or game.pointerDown or game.stable<.25 then return end
    if not world:MapDestinationReady(game.zoom,game.clarity) then return end
    Flags().mapOpened=true
    feedback:Play("paper_understood")
    Save()
end

local function CanWalk(x, z)
    if game.level==7 and x>-2 and x<2 then return false end -- Crossing is a protected, reversible-to-bank action.
    -- 碰撞区域（XZ 平面，单位米）：地面矩形/桥条由 World 定义。
    -- [近端岛] === 近桥 |短缝补片| 远桥 === [远端岛]
    -- 目标：只在地面/开启的门/已连接的桥面寻路；海面、关闭的门不可穿越。
    -- 网格只走四邻，避免斜线擦角钻门；最后一小段再次采样检查。
    return world:IsWalkable(x, z)
end

local GRID = 0.35
local function CellKey(x, z) return x .. ":" .. z end
-- Connect an exact point on the narrow deck to reachable grid vertices.
-- The closest rounded vertex can sit inside a rail on either leg of a trip.
local function DeckCells(point)
    local cells={}
    for x=math.floor(point.x/GRID),math.ceil(point.x/GRID) do
        for z=math.floor(point.z/GRID),math.ceil(point.z/GRID) do
            if world:CanStep(point.x,point.z,x*GRID,z*GRID) then
                cells[#cells+1]={x=x,z=z}
            end
        end
    end
    return cells
end
local function FindPath(target)
    local start = world:GetPlayerPosition()
    local deck=game.level==1
    local queue,targets={},{}
    if not deck and CanWalk(target.x,target.z) and world:CanStep(start.x,start.z,target.x,target.z) then return {target} end
    if deck then
        if not CanWalk(target.x,target.z) then return nil end
        target=Vector3(target.x,world:GroundHeight(target.x,target.z),target.z)
        if world:CanStep(start.x,start.z,target.x,target.z) then return {target} end
        queue,targets=DeckCells(start),DeckCells(target)
    else
        local sx,sz=math.floor(start.x/GRID+.5),math.floor(start.z/GRID+.5)
        local tx,tz=math.floor(target.x/GRID+.5),math.floor(target.z/GRID+.5)
        if not CanWalk(tx*GRID,tz*GRID) then return nil end
        queue,targets={{x=sx,z=sz}},{{x=tx,z=tz}}
    end
    if #targets==0 then return nil end
    local seen,goals={},{}
    for _,c in ipairs(queue) do seen[CellKey(c.x,c.z)]=true end
    for _,c in ipairs(targets) do goals[CellKey(c.x,c.z)]=true end
    local head,last=1,nil
    while head <= #queue and head < 7000 do
        local c = queue[head]
        head = head + 1
        local key = CellKey(c.x, c.z)
        if goals[key] then last=c break end
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local nx, nz = c.x + d[1], c.z + d[2]
            local nk = CellKey(nx, nz)
            if math.abs(nx) < 36 and math.abs(nz) < 30 and not seen[nk] and world:CanStep(c.x * GRID, c.z * GRID, nx * GRID, nz * GRID) then
                seen[nk]=true
                queue[#queue + 1] = { x = nx, z = nz, previous=c }
            end
        end
    end
    if not last then return nil end
    local reverse = {}
    while last and (deck or last.previous) do
        reverse[#reverse+1]=Vector3(last.x*GRID,start.y,last.z*GRID)
        last=last.previous
    end
    local path = {}
    for i = #reverse,1,-1 do path[#path+1]=reverse[i] end
    if deck then path[#path+1]=target end
    return path
end

local function WalkTo(position, pending)
    local path = FindPath(position)
    if not path then Tell("这边暂时没有可通行的路，试试入口附近或换个角度。") return false end
    game.path, game.pathIndex, game.pending = path, 1, pending or ""
    return true
end

local function Approach(h)
    if h.approach and WalkTo(h.approach, h.id) then return true end
    local pos = h.position
    for radius = 0.7, 1.5, 0.4 do
        for a = 0, 7 do
            local angle = a * math.pi / 4
            local p = Vector3(pos.x + math.cos(angle) * radius, 0, pos.z + math.sin(angle) * radius)
            if CanWalk(p.x, p.z) then
                local path = FindPath(p)
                if path then
                    game.path, game.pathIndex, game.pending = path, 1, h.id
                    return true
                end
            end
        end
    end
    Tell("暂时无法走到这里。请从入口一侧靠近。")
    return false
end

local function ShowDialogue(who)
    if who == "motherGarden" then game.motherLine = game.motherLine + 1 end
    game.card, game.speaker, game.cardBand = "dialogue", who, State.Snap(game.clarity)
    local data = State.Dialogue(who, game.cardBand, Flags(),
        (who == "motherGarden" and game.motherLine) or nil)
    data.active = game.released and game.stable >= 0.25
    data.clarity = game.clarity
    hud:ShowCard("dialogue", data)
    feedback:Play("conversation_open")
end

local function CancelEaselSelection()
    if game.level~=8 or game.busy~="" then return end
    Garden.Select(world,false)
    game.path,game.pending,game.pathIndex={},"",1
end

local function Act(id)
    local f = Flags()
    local target=Hotspot(id)
    if target and target.family then
        game.path,game.pending,game.pathIndex={},"",1
        if game.level==8 then world.garden.menuOpen=false end
        local toward=target.position-world:GetPlayerPosition() --[[@as Vector3]]
        world.player.worldRotation=Quaternion(0,math.deg(math.atan(-toward.x,-toward.z)),0)
        ShowDialogue(id)
        return
    end
    if game.level == 1 then
        if id == "map" then
            if not Allowed(Hotspot("map")) then Tell("",HINTS[1]) return end
            if not f.mapOpened then feedback:Play("paper_understood") end
            f.mapOpened = true
            Save()
        elseif id == "forest" then Tell("","点小人头顶的气泡出发。") end
    elseif game.level == 2 then
        if id == "key" then
            if f.keyCollected or State.Snap(game.clarity) < 75 then return end
            f.keyCollected, f.keyTaken = true, true
            state:Add("key")
            feedback:Play("item_key") hud:Pickup("key",world.camera:WorldToScreenPoint(Hotspot("key").position))
            Save()
            world:SetFlag("keyTaken", true)
            Tell("钥匙收好了。","选中它，试试门锁。")
        elseif id == "lock" then
            if f.gateOpened then Tell("门已打开。","点门后的地面走过去。")
            elseif state:Has("key") and game.selectedItem == "key" then
                game.path,game.pending={},""
                world.player.rotation=Quaternion(0,180,0)
                game.unlockFrom=world:GetPlayerPosition()
                game.unlockTo=world:UnlockStandPoint()
                if not world:CanStep(game.unlockFrom.x,game.unlockFrom.z,game.unlockTo.x,game.unlockTo.z) then
                    Tell("再往门锁前靠近一点。") return
                end
                game.unlockStarted=false
                game.busy,game.actionTime="unlocking",0
                Tell("转动钥匙……")
            else Tell("门锁需要钥匙。","先在草丛附近找找，再选中钥匙。") end
        elseif id == "exit" then
            if f.gateOpened then EnterLevel(state:NextLevel(2), false) else Tell("栅栏还锁着，先打开门。") end
        end
    elseif game.level == 3 then
        if id == "tavernDoor" then
            if not f.tavernDoorOpen then feedback:Play("door_wood") end
            f.tavernDoorOpen = true
            world:SetFlag("tavernDoorOpen", true)
            Save()
            WalkTo(world:MapPoint("A"), "")
            Tell("门开了，进去看看。")
        elseif id == "patron" or id == "picture" then
            if not f.inside then Tell("先从门口进入酒馆，屋外不能透墙读对话。") return end
            f.tavernConversationActive = true
            Save()
            ShowDialogue("patron")
        elseif id == "patronB" and f.inside then ShowDialogue("patronB") end
    elseif game.level == 4 then
        if id == "ticketClerk" then ShowDialogue("ticketClerk")
        elseif id == "plaque" then
            Tell(State.Snap(game.clarity) >= 75 and "发船时间：15:00。" or "牌子上的字有些模糊。")
        elseif id == "clock" then
            if not f.penMounted then
                if not state:Has("pen") or game.selectedItem ~= "pen" then Tell("钟面上少了一根时针。") return end
                f.penMounted, f.hourAngle = true, 300
                state:Remove("pen")
                game.selectedItem = ""
                Save()
                world:SetFlag("penMounted", true)
                world:SetHourAngle(300)
                feedback:Play("clock_pen_mount")
                Tell("笔成了时针。")
            end
            game.card = "clock"
            world:FocusClock()
            hud:ShowCard("clock", { active = f.penMounted,
                angle = f.hourAngle or 300, clarity = game.clarity })
        elseif id == "boat" or id == "exit" then
            local dockDelta=world:GetPlayerPosition()-world:MapPoint("B") --[[@as Vector3]]
            if dockDelta:Length()>.25 then WalkTo(world:MapPoint("B"),"boat") return end
            ShowDialogue("boat")
        end
    elseif game.level == 5 then
        if id == "farBank" or id == "exit" then
            local position=world:GetPlayerPosition()
            if position.x<2 then WalkTo(world.bridgeFar,"farBank") return end
            Flags().bridgeCrossed=true Save()
            local fromTarget,fromYaw,fromPitch=world.target,world:GetYaw(),world.pitch
            local fromSize,fromClarity=world.camera.orthoSize,game.clarity
            EnterLevel(state:NextLevel(5),false)
            if world:IsWalkable(position.x,position.z) then world:SetPlayer(position) end
            game.arrival={target=world.target,yaw=world:GetYaw(),pitch=world.pitch,size=world.camera.orthoSize,
                fromTarget=fromTarget,fromYaw=fromYaw,fromPitch=fromPitch,fromSize=fromSize}
            world.target,world.pitch=fromTarget,fromPitch
            world:SetViewSize(fromSize) world:SetYaw(fromYaw)
            game.clarity=fromClarity render:SetClarity(game.clarity)
            game.busy,game.actionTime="arrival",0
        end
    elseif game.level == 6 then
        if id == "guard" or id == "gate" then ShowDialogue("guard")
        elseif id == "cat" then
            if state:Has("fish") and game.selectedItem == "fish" and not f.catFed then
                f.catFed, f.fishOwned = true, false
                state:Remove("fish")
                game.selectedItem = ""
                Save()
                world:SetFlag("catFed", true)
                game.busy, game.actionTime = "cat", 0
                feedback:Play("cat_eat")
                Tell("小猫吃饱了，正朝孤独的守卫走去。")
            else ShowDialogue("cat") end
        elseif id == "rod" and not f.rodOwned then
            f.rodOwned = true
            state:Add("rod")
            feedback:Play("item_soft") hud:Pickup("rod",world.camera:WorldToScreenPoint(Hotspot("rod").position))
            Save()
            world:SetFlag("rodOwned", true)
            Tell("钓竿收进了行囊。")
        elseif id == "fishSpot" then
            if f.catFed then Tell("小猫已经吃饱，不需要再钓任务鱼。")
            elseif state:Has("fish") then Tell("行囊里已经有一条鱼了。")
            elseif not f.rodOwned then Tell("还没有钓竿。")
            else game.busy, game.actionTime = "fishing", 0 feedback:Play("fishing_cast") Tell("抛竿……水面泛起涟漪。") end
        elseif id == "exit" then
            if f.gateOpened and (world:GetPlayerPosition()-world:MapPoint("E")):Length()<0.24 then
                f.chapterComplete = true
                Save()
                EnterLevel(state:NextLevel(6),false)
            elseif not f.gateOpened then Tell("守卫仍在门前。") end
        end
    elseif game.level==7 then
        if id=="lilies" then
            if not world.garden.linked then Tell("叶子之间，还隔着水。") return end
            local side=world:GetPlayerPosition().x<0 and -1 or 1
            game.gardenFrom=Vector3(side*2.5,.6,0) game.gardenTo=Vector3(-side*2.5,.6,0)
            world:SetPlayer(game.gardenFrom)
            game.busy,game.actionTime,game.path,game.pending="lilies",0,{},""
        elseif id=="exit" and world:GetPlayerPosition().x>=2 then EnterLevel(state:NextLevel(7),false) end
    elseif game.level==8 then
        if id=="easel" then
            local reopen=not world.garden.menuOpen
            CancelEaselSelection() world.garden.menuOpen=reopen
        elseif id:match("^easelSpot") and world.garden.selected then
            local slot=tonumber(id:match("(%d)$"))
            if slot==f.easelSlot then return end
            ---@type Vector3[]
            local slots=Garden.slots
            if not Garden.CanPlaceEasel(world,slots[slot or 1],f.easelTurn) then
                Tell("画架碰到墙了。","先在空处转正再推。") return
            end
            if not Garden.CanPushEasel(world,world.garden.easel.position,slots[slot or 1],f.easelTurn) then
                Tell("这条推行路线被挡住了。","换个落点或先转动画架。") return
            end
            game.pushSlot=slot game.gardenFrom=world.garden.easel.position game.gardenTo=slots[slot or 1]
            game.pushActorFrom=world:GetPlayerPosition()
            game.pushOffset=Garden.FrontOfEasel(Vector3.ZERO,f.easelTurn)
            game.pushDuration=math.max(1.2,(game.gardenTo-game.gardenFrom):Length()/1.8)
            game.busy,game.actionTime,game.path,game.pending="pushEasel",0,{},""
            Garden.Select(world,false)
        elseif id=="portal" and world.garden.portalReady then
            -- Reach the painting from the front, then enter its scene. The real
            -- wooden rest and rear brace remain visible and are never crossed.
            game.gardenFrom=world:GetPlayerPosition() game.gardenTo=Vector3(1.8,.6,.95)
            game.busy,game.actionTime,game.path,game.pending="portal",0,{},""
            feedback:Play("painting_enter")
        end
    elseif game.level==9 then
        if id=="greenhouse" then
            WalkTo(Vector3(1.5,.6,-.3),"")
        elseif id=="flowerMap" and world.garden.mapReady then
            f.chapterComplete=true ShowStoryEnding()
        end
    end
end

local function TurnEasel(delta)
    if game.level~=8 or game.busy~="" or game.card~="" or not (world.garden.menuOpen or world.garden.selected) then return end
    local f=Flags() local turn=(f.easelTurn+delta)%4
    if not Garden.CanPlaceEasel(world,world.garden.easel.position,turn) then
        Tell("画架碰到墙了。","先在空处转正再推。") return
    end
    f.easelTurn=turn
    Garden.ApplyEasel(world,f) game.stable=0 Save() feedback:Play("easel_turn_settle")
end

local function ChooseEaselPush()
    if game.level~=8 or game.busy~="" or game.card~="" or not world.garden.menuOpen then return end
    Garden.Select(world,true)
end

local function Interact(id, direct)
    if game.level == 0 or game.busy ~= "" or game.card ~= "" then return end
    if game.level == 6 and id == "gate" and Flags().gateOpened then id = "exit" end
    local h = Hotspot(id)
    if not Allowed(h) or not Visible(h) then
        feedback:Play("ui_unavailable")
        if game.autoplay then
            print(string.format("[近视/交互诊断] %s allowed=%s visible=%s yaw=%.1f", tostring(id), tostring(Allowed(h)), tostring(h and Visible(h)), world:GetYaw()))
        end
        if game.level == 1 then Tell("",HINTS[1]) end
        return
    end
    if not game.released or game.stable < 0.25 then Tell("先松手，让观察稳定片刻。") return end
    if h.family then
        -- The speaking spot is on this character's side of any greenhouse pane.
        if (world:GetPlayerPosition()-h.approach):Length()>.3 then WalkTo(h.approach,id)
        else Act(id) end
        return
    end
    if game.level==7 then
        if id=="lilies" or (id=="exit" and world:GetPlayerPosition().x<0) then
            if not world.garden.linked then Tell("叶子之间，还隔着水。") return end
            local side=world:GetPlayerPosition().x<0 and -1 or 1
            WalkTo(Vector3(side*2.5,.6,0),"lilies") return
        elseif id=="exit" then WalkTo(h.approach,"exit") return end
    elseif game.level==8 then
        if id:match("^easelSpot") then
            WalkTo(Hotspot("easel").approach,id) return
        elseif id=="easel" then Act(id) return
        elseif id=="portal" then WalkTo(h.approach,id) return end
    elseif game.level==9 and id=="flowerMap" then Act(id) return end
    if game.level == 5 and (id == "farBank" or id == "exit") then
        WalkTo(h.approach,id)
        return
    end
    if (game.level == 2 or game.level == 6) and id == "exit" then
        if not Flags().gateOpened then Tell("门还没有打开。","先完成门前的任务。") return end
        WalkTo(h.approach, "exit")
        return
    end
    if id == "tavernDoor" and (world:GetPlayerPosition() - h.approach):Length() > 0.35 then
        Approach(h)
        return
    end
    if game.level==2 and id=="lock" and not Flags().gateOpened and (world:GetPlayerPosition()-h.approach):Length()>.18 then
        Approach(h) return
    end
    if (world:GetPlayerPosition() - h.position):Length() > 2.0 and not direct then
        Approach(h)
    else Act(id) end
end

local function CardAction(action)
    if action == "menu" then HideCard() EnterLevel(0, false) return end
    if not game.released or game.stable < 0.25 or game.busy ~= "" then return end
    local f = Flags()
    if action == "takePen" and game.level==4 and game.card=="dialogue" and game.speaker=="daughterHarbor"
        and not game.pointerDown and not game.clarityDragging then
        local person=Hotspot("daughterHarbor")
        if not person or not Visible(person) or not state:TakePen(game.speaker,game.clarity) then return end
        Save()
        feedback:Play("item_soft")
        hud:Pickup("pen",world.camera:WorldToScreenPoint(person.position))
        HideCard()
        Tell("黑笔收好了。","可以在行囊里查看。")
        RefreshHUD()
    elseif action == "forest" and game.level == 1 and f.mapOpened and game.card=="" and State.Snap(game.clarity)==25 then
        Save()
        EnterLevel(2, false)
        feedback:Play("destination_depart")
    elseif action == "harbor" and game.level == 3 and game.speaker == "patron"
        and f.inside and f.tavernConversationActive and State.Snap(game.clarity) == 25 then
        EnterLevel(4, false)
        feedback:Play("destination_depart")
    elseif action == "castle" and game.level == 4 and game.speaker == "boat"
        and f.departureUnlocked and State.Snap(game.clarity) == 25 then
        HideCard()
        game.busy,game.actionTime="boarding",0
        game.boardingStart=world:GetPlayerPosition()
        feedback:Play("boat_board")
    end
end

-- Up close the head and feet can be well outside the usual hotspot radius.
-- Pick the visible model surface, including through the greenhouse glass.
---@param ray Ray
local function PickFamily(ray)
    for _, h in ipairs(world.hotspots) do
        if h.family and Allowed(h) then
            local hits=world.scene:GetComponent("Octree"):Raycast(ray,RAY_TRIANGLE,world.camera.farClip,DRAWABLE_GEOMETRY)
            for _, hit in ipairs(hits) do
                local node=hit.drawable and hit.drawable.node
                while node do
                    if node==h.node then return h end
                    if world.garden and node==world.garden.glass then break end
                    node=node.parent
                end
                if not node then return nil end
            end
        end
    end
end

local function ClickWorld(x, y)
    local scale = UI.GetScale()
    local w, h = graphics:GetWidth() / scale, graphics:GetHeight() / scale
    local heroTapped=false
    if game.level==1 then
        local p=world.camera:WorldToScreenPoint(world:GetPlayerPosition()+Vector3(0,1.8,0))
        heroTapped=((p.x*w-x)^2+(p.y*h-y)^2)<48^2
    end
    if game.level == 0 or game.busy ~= "" or game.card ~= "" then return end
    if heroTapped then
        if Flags().mapOpened then hud:ClearThought() end
        return
    end
    local ray=world.camera:GetScreenRay(x/w,y/h) --[[@as Ray]]
    if world:GateHit(ray) then Interact("lock",false) return end
    local family=PickFamily(ray)
    if family then Interact(family.id,false) return end
    local best = ""
    ---@type number
    local nearestDistance = (game.level==1 and 18 or 52)^2
    for _, hotspot in ipairs(world.hotspots) do
        if Allowed(hotspot) and Visible(hotspot) then
            local p = world.camera:WorldToScreenPoint(hotspot.position)
            local d = (p.x * w - x) ^ 2 + (p.y * h - y) ^ 2
            if d < nearestDistance then best, nearestDistance = hotspot.id, d end
        end
    end
    if best ~= "" then Interact(best, false) return end
    if game.level==8 and world.garden.selected then
        Tell("这里放不下画架。","点场景里的落点推动，或点“取消选择”。") return
    end
    if game.level==8 and world.garden.menuOpen then CancelEaselSelection() end
    if math.abs(ray.direction.y) < 0.001 then return end
    if game.level==9 and world.garden.mapReady then
        local t=(1.1-ray.origin.y)/ray.direction.y
        local flowerX=ray.origin.x+ray.direction.x*t
        local flowerZ=ray.origin.z+ray.direction.z*t
        if math.abs(flowerX)<2.8 and flowerZ>-.4 and flowerZ<3.6 then Act("flowerMap") return end
    end
    local point = world:GroundPoint(ray)
    if not point then Tell("那里不是可走的地面。请沿台阶前进。") return end
    if game.level==7 and (point.x*world:GetPlayerPosition().x<0 or math.abs(point.x)<2) then
        Interact("lilies",false) return
    end
    if CanWalk(point.x, point.z) then WalkTo(Vector3(point.x, 0, point.z), "")
    else Tell("那里不是可走的地面。可以旋转视角寻找道路。") end
end

local function BuildInputSurface()
    -- UI 库手势识别器只覆盖单指手势，双指缩放在这里自行跟踪：
    -- 记录每根手指的位置，两指在屏时以间距增量驱动 Zoom，并抑制拖动与误点击。
    local touches = {}
    local pinchDist, pinchActive = nil, false
    local function touchCount()
        local count = 0
        for _ in pairs(touches) do count = count + 1 end
        return count
    end
    local function pinchDistance()
        local first, second
        for _, t in pairs(touches) do
            if not first then first = t else second = t break end
        end
        if not first or not second then return nil end
        return math.sqrt((first.x - second.x)^2 + (first.y - second.y)^2)
    end
    return UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        children = { render:CreateWidget() },
        onPointerDown = function(event)
            touches[event.pointerId] = {x = event.x, y = event.y}
            if touchCount() >= 2 and not pinchActive then
                pinchActive = true
                pinchDist = pinchDistance()
                game.pointerDown, game.dragged = false, true
                return
            end
            if game.busy ~= "" or (game.card ~= "" and game.card~="dialogue") then return end
            if game.pointerDown then game.pointerDown, game.dragged = false, true return end
            if not event:IsPrimaryAction() then return end
            game.pointerDown, game.pointerId, game.dragged = true, event.pointerId, false
            game.pointerX, game.pointerY, game.lastX, game.lastY = event.x, event.y, event.x, event.y
            game.menuTimer = 0
        end,
        onPointerMove = function(event)
            if touches[event.pointerId] then
                touches[event.pointerId].x, touches[event.pointerId].y = event.x, event.y
            end
            if pinchActive then
                local dist = pinchDistance()
                if dist and pinchDist then
                    Zoom((dist - pinchDist) * 0.012)
                    pinchDist = dist
                end
                return
            end
            if not game.pointerDown or event.pointerId ~= game.pointerId then return end
            if (event.x - game.pointerX) ^ 2 + (event.y - game.pointerY) ^ 2 > 64 then game.dragged = true end
            if game.dragged and game.level > 0 then Rotate((event.x - game.lastX) * 0.4) end
            game.lastX, game.lastY = event.x, event.y
        end,
        onPointerUp = function(event)
            touches[event.pointerId] = nil
            if pinchActive then
                -- 双指阶段结束（任一指抬起即收尾），不触发点击。
                if touchCount() < 2 then pinchActive, pinchDist = false, nil end
                return
            end
            if not game.pointerDown or event.pointerId ~= game.pointerId then return end
            game.pointerDown = false
            if not game.dragged then
                if game.card=="dialogue" then HideCard() end
                ClickWorld(event.x, event.y)
            end
        end,
        onPointerCancel = function(event)
            if event and event.pointerId then touches[event.pointerId] = nil end
            if touchCount() < 2 then pinchActive, pinchDist = false, nil end
            game.pointerDown, game.menuActive, game.menuTimer = false, false, 0
        end,
    }
end

function Start()
    graphics.windowTitle = "近视 · 第一段旅程"
    renderer.hdrRendering = false
    input.mouseMode, input.mouseVisible = MM_ABSOLUTE, true
    state = State.New()
    for _, arg in ipairs(GetArguments()) do
        if arg:match("^%-demo%-") then state.persistence = false end
        if arg=="-demo-qa" then _G.NearSightQA={} end
        if arg == "-validate" or arg == "-tool_mode" or arg == "-graphicsheadless" or arg == "-graphicssurfaceless" then game.toolMode = true end
    end
    state:Load()
    state:LoadPreferences()
    -- 自动回归从新档跑完整旅程；玩家旧存档会让“开始游戏”弹确认而卡住。
    if game.autoplay then state:Reset() end
    world = World.New()
    feedback=Feedback.New(world.scene) feedback:SetMuted(state.data.muted==true)
    feedback:SetVolumes((state.data.bgmVolume or 100)/100,(state.data.sfxVolume or 100)/100)
    audioEvents=AudioEvents.New(feedback)
    render = Render.New(world.scene, world.camera,SceneClarity())
    hud = HUD.New({
        clarity = SetClarity, menu = ChooseMenu, menuActivate = ActivateMenu, rotate = Rotate, zoom = Zoom, turnEasel=TurnEasel,
        pushEasel=ChooseEaselPush,cancelEasel=CancelEaselSelection,
        resetCamera = function()
            if game.busy ~= "" or game.card=="clock" then return end
            world:SetYaw(world.defaultYaw)
            game.zoom = 1
            world:SetViewSize(world.baseOrthoSize or 17)
            game.stable = 0
        end,
        interact = function() Interact(game.nearest, false) end,
        selectItem = function(id)
            feedback:Play("ui_accept")
            hud.inventoryExpanded=false
            if game.card == "inventory" then
                game.selectedItem = id
                CloseOverlay()
            else game.selectedItem = game.selectedItem == id and "" or id end
        end,
        pause = function() OpenUtility("pause") end,
        settings = function() OpenUtility("settings") end,
        inventory = function() OpenUtility("inventory") end,
        motion = function(enabled)
            state.data.reducedMotion = not enabled
            hud.reducedMotion=not enabled
            world.seaBackdrop.motion = enabled
            state:SavePreferences()
            if game.level > 0 then Save() end
        end,
        sound=function(enabled)
            state.data.muted=not enabled feedback:SetMuted(not enabled)
            state:SavePreferences()
            if game.level>0 then Save() end
        end,
        volume=function(kind,value)
            value=math.max(0,math.min(100,math.floor((tonumber(value) or 100)+0.5)))
            if kind=="bgm" then state.data.bgmVolume=value else state.data.sfxVolume=value end
            feedback:SetVolumes((state.data.bgmVolume or 100)/100,(state.data.sfxVolume or 100)/100)
            state:SavePreferences()
        end,
        tutorial=function(enabled)
            state.data.tutorialEnabled=enabled==true
            state:SavePreferences()
            if game.level>0 then Save() end
            UpdateTutorial(0)
        end,
        showHint = function() OpenUtility("help") end,
        goMenu = function() if Save() then EnterLevel(0,false) else hud:ShowHint("保存失败，请再次选择主菜单重试。") end end,
        restartLevel = function() if game.level > 0 then EnterLevel(game.level, false) end end,
        confirmNew = function() HideCard() BeginVoyage(false) end,
        cancelNew = function() HideCard() game.menuActive = false end,
        closeCard = CloseOverlay,
        cardAction = CardAction, cancelGesture = CancelGesture,
        mapDestination = function() CardAction("forest") end,
        clockAngle = function(angle, released)
            if game.level ~= 4 or game.busy ~= "" then return end
            if not released and game.clockReleased then game.clockBeforeDrag = Flags().hourAngle or 300 end
            game.clockReleased = released
            game.stable = 0
            if Flags().penMounted then
                local before=Flags().hourAngle or 300
                if not released and math.abs((angle-before+180)%360-180)>=2 then feedback:Play("clock_turn") end
                Flags().hourAngle = released and math.floor(angle / 30 + 0.5) * 30 or angle
                world:SetHourAngle(Flags().hourAngle)
                if released then Save() end
            end
        end,
    })
    hud:Build(BuildInputSurface())
    world.seaBackdrop.motion = state.data.reducedMotion ~= true
    EnterLevel(0, false)
    for _, arg in ipairs(GetArguments()) do
        local level = tonumber(arg:match("^%-demo%-level=(%d)$"))
        if level and level >= 1 and level <= 9 then
            state:Reset()
            EnterLevel(level, false)
        end
        if arg == "-demo-selftest" then print("[近视/测试] 断言通过：" .. State.SelfTest()) end
        local clarity = tonumber(arg:match("^%-demo%-clarity=(%d+)$"))
        if clarity then SetClarity(clarity, true) end
        if arg == "-demo-artview" then
            hud.menuPanel:SetVisible(false)
            hud.gamePanel:SetVisible(false)
            game.artView = true
        end
        if arg == "-demo-uitest" then
            hud.focusArc:Select(25)
            assert(game.released and game.clarity == 25, "固定档位未提交")
            SetClarity(38, true)
            assert(game.clarity == 50, "不允许中间清晰度")
            SetClarity(100, true)
            print("[近视/测试] 五档调焦与离散提交通过")
        end
        if arg == "-demo-autoplay" then game.autoplay = true end
    end
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent(world.scene, "SceneDrawableUpdateFinished", "HandleNearSightAttachments")
    -- 仅受控验证入口启用；普通游戏不暴露测试接口，也不改动玩家存档。
    if _G.NearSightQA then
        _G.NearSightQA.api = {
            game = game, world = world, state = state, hud = hud,feedback=feedback,
            utility = OpenUtility, closeOverlay = CloseOverlay,
            interact = Interact, clarity = SetClarity, action = CardAction,
            enter = EnterLevel, hideCard = HideCard, allowed = Allowed,
            visible = Visible, hotspot = Hotspot, walk = WalkTo, save = Save,
            click = ClickWorld, update = HandleUpdate, zoom = Zoom, render = render,turnEasel=TurnEasel,
            menu = ChooseMenu, menuActivate = ActivateMenu,tutorial=tutorial,
        }
    end
    print("[近视] v0.28：瓶中船、寻找太阳与新的旅程顺序")
end

function HandleNearSightAttachments()
    if world.UpdateAttachments then world:UpdateAttachments() end
end

local function UpdateCard()
    if game.card ~= "dialogue" and game.card ~= "map" and game.card ~= "clock" then return end
    local band = State.Snap(game.clarity)
    local active = game.released and game.stable >= 0.25 and not game.pointerDown
    if game.card == "dialogue" then
        local data = State.Dialogue(game.speaker, band, Flags(),
            (game.speaker == "motherGarden" and game.motherLine) or nil)
        local hotspot=Hotspot(game.speaker)
        if hotspot then
            local p=world.camera:WorldToScreenPoint(hotspot.position+Vector3(0,1,0))
            local scale=UI.GetScale()
            data.anchorX,data.anchorY=p.x*graphics:GetWidth()/scale,p.y*graphics:GetHeight()/scale
            data.visible=Visible(hotspot)
            if game.level==3 and game.speaker=="patron" then
                local peer=Hotspot("patronB") local q=world.camera:WorldToScreenPoint(peer.position+Vector3(0,1,0))
                data.peerX,data.peerY=q.x*graphics:GetWidth()/scale,q.y*graphics:GetHeight()/scale
                data.peerVisible=Visible(peer)
                data.peer=State.Dialogue("patronB",band,Flags())
            end
        end
        data.speaker=game.level..":"..game.speaker
        data.active, data.clarity = active and band == 25, game.clarity
        hud:UpdateCard(data)
    elseif game.card == "map" then
        hud:UpdateCard({ active = active and Allowed(Hotspot("map")), zoom = game.zoom, clarity = game.clarity })
    elseif game.card == "clock" then
        local p=world.camera:WorldToScreenPoint(Vector3(3.1,3.85,1.35))
        local q=world.camera:WorldToScreenPoint(Vector3(3.9,3.85,1.35))
        local scale=UI.GetScale()
        hud:UpdateCard({ active = Flags().penMounted,
            angle = Flags().hourAngle or 300, clarity = game.clarity,
            tutorialHint=game.tutorialGuide,
            clockX=p.x*graphics:GetWidth()/scale,clockY=p.y*graphics:GetHeight()/scale,
            clockSize=math.abs(q.x-p.x)*graphics:GetWidth()/scale*2})
    end
    game.cardBand = band
end

local function UpdateAction(dt)
    if game.busy == "" then return end
    game.actionTime = game.actionTime + dt
    if game.busy=="pushEasel" then
        local align=math.min(1,game.actionTime/.22)
        if align<1 then
            local target=game.gardenFrom+game.pushOffset
            local p=game.pushActorFrom:Lerp(target,align*align*(3-2*align))
            world:MovePlayerAlongAction(p)
        else
            local t=math.min(1,(game.actionTime-.22)/game.pushDuration)
            local u=t*t*(3-2*t) local p=game.gardenFrom:Lerp(game.gardenTo,u)
            world.garden.easel.position=p world:MovePlayerAlongAction(p+game.pushOffset)
            if t>=1 then
                Flags().easelSlot=game.pushSlot Garden.ApplyEasel(world,Flags())
                Garden.Select(world,false)
                game.busy,game.pending,game.path,game.pathIndex="","",{},1
                game.pushSlot=nil game.stable=0
                Save() feedback:Play("easel_turn_settle")
            end
        end
        -- Keep looking at the canvas while walking sideways/backwards with it.
        world.player.worldRotation=Quaternion(0,Flags().easelTurn*90+180,0)
    elseif game.busy=="lilies" or game.busy=="portal" then
        local kind=game.busy local t=math.min(1,game.actionTime/(kind=="lilies" and 2.2 or 1.2))
        local u=t*t*(3-2*t) local p=game.gardenFrom:Lerp(game.gardenTo,u)
        if kind=="lilies" then p.y=world:SurfaceHeight(p.x,p.z) or p.y end
        world:MovePlayerAlongAction(p)
        if t>=1 then
            game.busy=""
            if kind=="lilies" then Flags().liliesCrossed=true Save()
            else Flags().portalEntered=true Save() EnterLevel(9,false) end
        end
    elseif game.busy == "unlocking" then
        -- Take the final small step to the keyhole instead of reaching from a
        -- rounded navigation cell. The same collision check protects every step.
        local align=math.min(1,game.actionTime/.28)
        if not game.unlockStarted then
            local u=align*align*(3-2*align)
            local p=game.unlockFrom:Lerp(game.unlockTo,u)
            local from=world:GetPlayerPosition()
            if not world:CanStep(from.x,from.z,p.x,p.z) then
                game.busy="" Tell("再往门锁前靠近一点。") return
            end
            world:MovePlayerAlongAction(p)
            if align<1 then return end
            world.player.rotation=Quaternion(0,180,0)
            world:BeginUnlock() game.unlockStarted=true
        end
        local t=game.actionTime-.28
        world:GateProgress((t-.75)/.95)
        if t>=1.7 then
            Flags().gateOpened=true state:Remove("key") game.selectedItem=""
            world:SetFlag("gateOpened",true)
            game.busy="" Save() Tell("门开了。")
        end
    elseif game.busy == "sailing" then
        world:Sail(math.min(1, game.actionTime / 2.2))
        if game.actionTime >= 2.2 then
            if game.resume then EnterLevel(state.data.currentLevel, true) else EnterLevel(1, false) end
        end
    elseif game.busy == "fishing" and game.actionTime >= 1.6 then
        local f = Flags()
        f.fishObtained, f.fishOwned = true, true
        state:Add("fish")
        world:SetFlag("fishObtained",true)
        feedback:Play("fishing_catch") hud:Pickup("fish",world.camera:WorldToScreenPoint(world:GetPlayerPosition()+Vector3(0,1,0)))
        game.busy = ""
        Save()
        Tell("钓到了一条鱼。")
    elseif game.busy == "cat" then
        world:CatJourney(math.min(1,game.actionTime/world.catJourneyDuration))
        if game.actionTime >= world.catJourneyDuration then
            local f = Flags()
            f.catWithGuard, f.gateOpened = true, true
            game.busy = ""
            Save()
            world:SetFlag("catWithGuard",true)
            world:SetFlag("gateOpened", true)
            feedback:Play("castle_gate_open")
            Tell("有了小猫陪伴，守卫露出了笑容。门开了，走进去吧。")
        end
    elseif game.busy=="boarding" then
        local t=math.min(1,game.actionTime/1.2)
        local p=game.boardingStart:Lerp(world.boardingDestination,t)
        world:MovePlayerAlongAction(Vector3(p.x,world:GroundHeight(p.x,p.z),p.z))
        if t>=1 then EnterLevel(state:NextLevel(4),false) end
    elseif game.busy=="arrival" then
        local a=game.arrival
        local t=math.min(1,game.actionTime/1.4)
        local u=t*t*(3-2*t)
        world.target=a.fromTarget:Lerp(a.target,u)
        world.pitch=a.fromPitch+(a.pitch-a.fromPitch)*u
        world:SetViewSize(a.fromSize+(a.size-a.fromSize)*u)
        world:SetYaw(a.fromYaw+((a.yaw-a.fromYaw+180)%360-180)*u)
        if t>=1 then game.busy="" Save() end
    end
end

local function UpdateWalk(dt)
    if game.busy ~= "" or game.card ~= "" then return end
    local target = game.path[game.pathIndex]
    if target then
        local before=world:GetPlayerPosition()
        if world:MovePlayer(target, dt) then game.pathIndex = game.pathIndex + 1 end
        if (game.level==1 or game.level==2) and not state.data.tutorialLearned.walk then
            game.walkLessonDistance=(game.walkLessonDistance or 0)+(world:GetPlayerPosition()-before):Length()
            if game.walkLessonDistance>=.45 then state.data.tutorialLearned.walk=true Save() end
        end
    elseif game.pending ~= "" and game.released and game.clockReleased
        and game.stable >= 0.25 and not game.pointerDown then
        local pending = game.pending
        game.pending, game.path = "", {}
        local h = Hotspot(pending)
        if Allowed(h) and Visible(h) then Act(pending) end
    end
    if not game.released or not game.clockReleased or game.stable < 0.25 or game.pointerDown then return end
    if game.level == 2 and Flags().gateOpened then
        local exit = Hotspot("exit")
        if exit and (world:GetPlayerPosition() - exit.approach):Length() < 0.55 then EnterLevel(state:NextLevel(2), false) end
    elseif game.level==5 and world:GetPlayerPosition().x>=2.3 then
        Act("farBank")
    elseif game.level == 6 and Flags().gateOpened and not Flags().chapterComplete then
        local exit = Hotspot("exit")
        if exit and (world:GetPlayerPosition() - exit.approach):Length() < 0.24 then Act("exit") end
    end
end

RefreshHUD=function()
    if game.storyEnding then return end
    local nearest, nearestName, distance = "", "观察 / 互动", 999
    local familyNearby=false
    if game.level > 0 then
        for _, h in ipairs(world.hotspots) do
            if Allowed(h) and Visible(h) then
                local d = (world:GetPlayerPosition() - h.position):Length()
                if d < distance then
                    nearest, nearestName, distance = h.id, h.name, d
                    familyNearby=h.family==true
                end
            end
        end
    end
    game.nearest = nearest
    if game.level==1 then world:UpdateMapFocus(game.zoom,game.clarity) end
    UpdateTutorial(game.tutorialDt or 0) game.tutorialDt=0
    local title = game.level == 0 and "瓶中海" or LEVELS[game.level][1]
    local goal = game.level == 0 and "拨动菜单，让边界慢慢变轻。" or LEVELS[game.level][2]
    local message=""
    if (game.messageTime or 0)>0 then
        message=game.message..(GuideEnabled() and game.messageHint or "")
    end
    hud:Refresh({ level = game.level, displayIndex = State.RouteIndex(game.level), chapter = "第一段旅程", title = title,guide=game.tutorialGuide,reducedMotion=state.data.reducedMotion,
        tutorialActive=game.tutorialGuide~="",tutorialEnabled=state.data.tutorialEnabled~=false,
        manualHints=UsesManualHints(),hintsOpen=state.data.lateHintsEnabled==true,
        goal = goal, clarity = game.clarity, selectedItem = game.selectedItem,
        inventory = state:Inventory(), message = message,
        nearest = nearestName, familyNearby = familyNearby, canInteract = nearest ~= "" and game.busy == "",
        menuIndex = game.menuIndex, hasSave = state.hasSave, busy = game.busy ~= "", canPause = CanPause(),
        progress = State.RouteIndex(game.level) / 9,
    })
    UpdateCard()
end

-- 仅通过命令行启用的确定性回归；使用同一组交互与寻路函数，不写玩家存档。
local autoTasks = {}
local function AutoTask(name, action, done)
    autoTasks[#autoTasks + 1] = { name = name, action = action, done = done }
end
local function SetupAutoplay()
    AutoTask("主动选择开始", function() ActivateMenu(3) end, function() return game.level == 1 end)
    AutoTask("放大看清地图", function() world:SetYaw(world.defaultYaw) Zoom(0.65) SetClarity(100,true) end, function() return game.stable > 0.4 end)
    AutoTask("看清地图自动出现气泡", function() end, function() return Flags().mapOpened and game.card=="" end)
    AutoTask("把林间文字调成图片", function() SetClarity(25,true) end, function() return game.stable>.4 end)
    AutoTask("头顶气泡进入林间", function() CardAction("forest") end, function() return game.level == 2 and game.clarity==25 end)
    AutoTask("转过草丛看清钥匙", function() SetClarity(100,true) world:SetYaw(90) end, function() return game.stable>.4 end)
    AutoTask("高清拾取钥匙", function() Interact("key", false) end, function() return Flags().keyCollected end)
    AutoTask("钥匙打开栅栏", function() game.selectedItem = "key" Interact("lock", false) end, function() return Flags().gateOpened end)
    AutoTask("实际走过栅栏", function() Interact("exit", false) end, function() return game.level == 7 end)
    AutoTask("高清荷叶仍有水隙", function() end,
        function() return game.stable>.4 and not world.garden.linked end)
    AutoTask("低清让荷叶连成路", function() SetClarity(25,true) end,
        function() return game.stable>.4 and world.garden.linked end)
    AutoTask("荷叶实际过岸", function() Interact("lilies",false) end,
        function() return Flags().liliesCrossed and game.busy=="" and game.pending=="" and game.pathIndex>#game.path end)
    AutoTask("荷塘小船前往小镇", function() Interact("exit",false) end,
        function() return game.level==3 and game.clarity==25 end)
    AutoTask("转向酒馆侧门", function() world:SetYaw(330) end, function() return game.stable > 0.4 end)
    AutoTask("进入酒馆", function() Interact("tavernDoor", false) end, function() return Flags().tavernEntered end)
    AutoTask("激活酒客对话", function() Interact("patron", false) end, function() return game.speaker == "patron" end)
    AutoTask("把对话调成图片", function() SetClarity(25, true) end, function() return game.stable > 0.4 end)
    AutoTask("港口图片进入L4", function() CardAction("harbor") end, function() return game.level == 4 end)
    AutoTask("与港口小满交谈", function() Interact("daughterHarbor", false) end, function() return game.speaker=="daughterHarbor" and game.card=="dialogue" end)
    AutoTask("点击笔图片领取", function() CardAction("takePen") end, function() return state:Has("pen") and game.card=="" end)
    AutoTask("安装黑笔", function() game.selectedItem = "pen" Interact("clock", false) end, function() return Flags().penMounted and game.card == "clock" end)
    AutoTask("切换时针用途", function() SetClarity(25, true) end, function() return game.stable > 0.4 end)
    AutoTask("时针停在三点", function()
        assert(hud.cardSlider, "时针滑轨未创建")
        hud.cardSlider:SetValue(90)
        hud.cardSlider.props.onChangeEnd(hud.cardSlider, 90)
    end, function() return Flags().departureUnlocked end)
    AutoTask("观察出航船", function() Interact("boat", false) end, function() return game.speaker == "boat" end)
    AutoTask("登船抵达石桥岛", function() CardAction("castle") end, function() return game.level == 5 and game.clarity==25 end)
    AutoTask("高清直接走石桥", function()
        world:SetYaw(30) SetClarity(100,true)
    end, function() return game.stable>.4 and world:CanStep(-2,.0,2,.0) end)
    AutoTask("实际过桥到安全点", function() Interact("farBank", false) end, function() return game.level == 6 and game.busy=="" end)
    AutoTask("取得钓竿", function() Interact("rod", false) end, function() return Flags().rodOwned end)
    AutoTask("安全岸边钓鱼", function() Interact("fishSpot", false) end, function() return state:Has("fish") end)
    AutoTask("喂猫并等候开门", function() game.selectedItem = "fish" Interact("cat", false) end, function() return Flags().gateOpened and game.busy == "" end)
    AutoTask("实体穿过古堡抵达画园", function() Interact("exit", false) end, function() return game.level==8 and state:Level(6).chapterComplete end)
    AutoTask("检查最终状态", function()
        assert(game.level==8 and state:Level(6).chapterComplete, "穿过古堡后应进入画园")
        assert(state:Level(7).liliesCrossed, "荷塘应在石桥之前通过")
        assert(state:Level(5).bridgeCrossed, "桥通过状态未保存")
        assert(not state:Has("fish") and not state:Has("key") and not state:Has("pen"), "任务道具重复消耗或残留")
        assert(state:Level(6).catFed and state:Level(6).catWithGuard and state:Level(6).gateOpened, "小猫与门状态不同步")
        print("[近视/自动回归] 新顺序L0→L1→L2→L7→L3→L4→L5→L6→L8全部通过，含清晰度、寻路与道具状态")
    end, function() return true end)
    game.autoStep, game.autoTimer, game.autoStarted = 1, 0, false
end
local function UpdateAutoplay(dt)
    if not game.autoplay then return end
    local task = autoTasks[game.autoStep]
    if not task then game.autoplay = false return end
    game.autoTimer = game.autoTimer + dt
    if not game.autoStarted and game.autoTimer >= 0.6 then
        game.autoStarted = true
        print("[近视/自动回归] " .. game.autoStep .. "/" .. #autoTasks .. " " .. task.name)
        task.action()
    end
    if game.autoStarted and task.done() then
        game.autoStep, game.autoTimer, game.autoStarted = game.autoStep + 1, 0, false
    elseif game.autoTimer > 16 then
        game.autoplay = false
        local p = world:GetPlayerPosition()
        error(string.format("自动回归未完成：%s；%s；位置%.2f,%.2f 路径%d/%d pending=%s", task.name, game.message, p.x, p.z, game.pathIndex, #game.path, game.pending))
    end
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = game.autoplay and (1 / 30) or math.min(eventData:GetFloat("TimeStep"), 0.1)
    feedback.uiTime=feedback.uiTime+dt
    if game.autoplay and #autoTasks == 0 then SetupAutoplay() end
    if (not input.focus or input.minimized) and not game.toolMode then
        CancelGesture()
        feedback:SetPaused(true,true)
        return
    end
    feedback:SetPaused(game.storyEnding and game.endingPaused or game.card=="pause" or game.card=="settings",false)
    if input:GetKeyPress(KEY_TAB) then
        hud:MoveFocus(input:GetKeyDown(KEY_LSHIFT) and -1 or 1)
    end
    if game.storyEnding then
        if input:GetKeyPress(KEY_ESCAPE) then CloseOverlay() return end
        if not game.endingPaused then
            world:Update(dt)
            local done=Ending.Update(world,dt)
            local ending=world.storyEnding
            if ending then render:SetClarity(ending.visualClarity) hud:UpdateEnding(ending.phase,false) end
            if done then EnterLevel(0,false) RefreshHUD() return end
            feedback:Update(dt) hud:Animate(dt)
        else hud:UpdateEnding(world.storyEnding and world.storyEnding.phase or 1,true) end
        render:Update(dt)
        return
    end
    if input:GetKeyPress(KEY_ESCAPE) and (game.busy == "" or CanPause()) then
        if game.card ~= "" then CloseOverlay()
        elseif game.level==8 and (world.garden.menuOpen or world.garden.selected) then CancelEaselSelection()
        elseif hud.inventoryExpanded then hud.inventoryExpanded=false
        elseif game.level > 0 then OpenUtility("pause") end
    end
    local paused = game.card == "pause" or game.card == "settings"
    feedback:SetPaused(paused,false)
    if paused then
        game.tutorialDt=0
        render:Update(dt)
        world.seaBackdrop:Update(0, world.camera)
        local key=table.concat({game.card,graphics:GetWidth(),graphics:GetHeight(),tostring(state.data.muted),tostring(state.data.reducedMotion),tostring(state.data.tutorialEnabled)},":")
        if game.pauseDisplay~=key then RefreshHUD() game.pauseDisplay=key end
        return
    end
    game.pauseDisplay=nil
    if game.busy == "" and game.level > 0 then
        if game.card=="clock" and UI.GetFocus()==hud.cardSlider then
            local step=input:GetKeyPress(KEY_LEFT) and -30 or input:GetKeyPress(KEY_RIGHT) and 30 or 0
            if step~=0 then hud:_Call("clockAngle",((Flags().hourAngle or 300)+step)%360,true) end
        elseif input:GetKeyPress(KEY_LEFT) then SetClarity(game.clarity - 25, true)
        elseif input:GetKeyPress(KEY_RIGHT) then SetClarity(game.clarity + 25, true) end
        if (game.card=="" or game.card=="dialogue" or (UsesManualHints() and game.card=="clock")) and input:GetKeyPress(KEY_H) then
            OpenUtility("help")
        end
        if game.card == "" then
            if input:GetKeyDown(KEY_A) then Rotate(-65 * dt) end
            if input:GetKeyDown(KEY_D) then Rotate(65 * dt) end
            if input:GetKeyPress(KEY_E) then Interact(game.nearest, false) end
            if input:GetKeyPress(KEY_I) then OpenUtility("inventory") end
            if input.mouseMoveWheel ~= 0 and not hud:IsFocusHovered() then Zoom(input.mouseMoveWheel * 0.1) end
        end
    end
    if game.released and game.clockReleased and not game.clarityDragging
        and not (hud.claritySlider and hud.claritySlider.state.dragging)
        and not (hud.cardClaritySlider and hud.cardClaritySlider.state.dragging)
        and not (hud.cardSlider and hud.cardSlider.state.dragging) then
        game.stable = game.stable + dt
        game.snapTimer = game.snapTimer + dt
        if game.level > 0 and game.snapTimer >= 0.15 and game.busy == "" then
            game.clarity = State.Snap(game.clarity)
            render:SetClarity(game.clarity)
        end
    else game.stable = 0 end
    if game.level == 0 then
        local fade = game.busy == "sailing" and math.max(0, 1-game.actionTime/.85) or 1
        world:SetBottleFocus(SceneClarity())
        world:SetBottleAlpha((.65+.35*State.BottleAlpha(game.clarity))*fade)
    elseif game.level == 4 then
        local f = Flags()
        if world.objects.penClip then world.objects.penClip:SetEnabledRecursive(f.penMounted and State.Snap(game.clarity)>=50) end
        if not f.departureUnlocked and State.ClockReady(f.penMounted, game.clarity,
            f.hourAngle or 300, game.stable, game.released and game.clockReleased) then
            f.departureUnlocked = true
            Save()
            world:SetFlag("departureUnlocked", true)
            feedback:Play("clock_departure_ready")
            HideCard()
            Tell("三点了，船在等你。")
        end
    end
    if game.level>=7 then
        local f=Flags() local cycles=f.flowerCycles or 0
        if Garden.Sync(world,f,game.clarity,game.zoom,dt,
            game.busy=="lilies" or (game.released and game.stable>=.25 and (not game.pointerDown or not game.dragged) and game.busy~="pushEasel")) then
            Save()
            if (f.flowerCycles or 0)>cycles then feedback:Play("flower_cycle"..math.min(3,f.flowerCycles)) end
        end
    end
    UpdateWalk(dt)
    SyncTavernPresence(false)
    UpdateAction(dt)
    world:Update(dt)
    ObserveFirstMap()
    audioEvents:Update(dt,game,world,state)
    feedback:Update(dt)
    render:Update(dt)
    hud:Animate(dt)
    hud:UpdateEasel(game.level==8 and (world.garden.menuOpen or world.garden.selected) and game.busy=="" and game.card=="",
        game.level==8 and world.camera:WorldToScreenPoint(world.garden.easel.position+Vector3(0,2.95,0)) or Vector3.ZERO,
        game.level==8 and world.garden.selected)
    local bubbleVisible=game.level==1 and Flags().mapOpened==true and game.card=="" and game.busy==""
    hud:UpdateMapBubble(bubbleVisible,world.camera:WorldToScreenPoint(world:GetPlayerPosition()+Vector3(0,3.35,0)),
        bubbleVisible and State.Dialogue("voyager",game.clarity,Flags()) or {},game.clarity,game.released and game.stable>=.25 and not game.pointerDown)
    game.messageTime = math.max(0, (game.messageTime or 0) - dt)
    UpdateAutoplay(dt)
    if game.busy=="" and not game.pointerDown and game.released and game.clockReleased
        and not game.clarityDragging and game.stable>=.25 and not (game.level==1 and not world.mapReady)
        and game.pathIndex>#game.path then
        game.tutorialDt=(game.tutorialDt or 0)+dt
    end
    game.uiTimer = game.uiTimer + dt
    if game.uiTimer >= 0.1 then
        game.uiTimer = 0
        if not game.artView then RefreshHUD() end
    end
end

function Stop()
    if game.clarityDragging or not game.clockReleased then CancelGesture() end
    if game.level > 0 then Save() end
    Ending.Clear(world)
    state:SavePreferences()
    if feedback then feedback:Dispose() end
    if render.Dispose then render:Dispose() end
    if hud.Dispose then hud:Dispose() end
    print("[近视] 场景和界面已关闭")
end
