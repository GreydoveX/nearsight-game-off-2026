-- 《近视》v0.10：纯 Lua 规则与本地存档；动画、交互及安全点由主线程编排。
---@alias NearSightLevel {mapOpened?:boolean,penOwned?:boolean,keyCollected?:boolean,keyTaken?:boolean,gateOpened?:boolean,tavernDoorOpen?:boolean,tavernEntered?:boolean,inside?:boolean,tavernConversationActive?:boolean,penMounted?:boolean,hourAngle?:number,departureUnlocked?:boolean,bridgeCrossed?:boolean,rodOwned?:boolean,fishObtained?:boolean,fishOwned?:boolean,catFed?:boolean,catWithGuard?:boolean,chapterComplete?:boolean,liliesCrossed?:boolean,portalEntered?:boolean,greenhouseEntered?:boolean,easelSlot?:number,easelTurn?:number,flowerCycles?:number,flowerHealth?:number,glassPresent?:boolean,flowerWilted?:boolean}
---@alias NearSightData {muted?:boolean,layoutVersion?:number,reducedMotion?:boolean,tutorialEnabled?:boolean,lateHintsEnabled?:boolean,tutorialLearned:{walk?:boolean},schemaVersion:number,currentLevel:number,lastSafePoint:{x:number,y:number,z:number},clarity:number,cameraPose:{yaw:number,zoom:number,facing?:number},inventory:string[],levels:table<string,NearSightLevel>}
---@alias NearSightDialogue {title:string,text:string,thought?:string,imageText?:string,symbol?:string,action?:string,actionText?:string}
---@class NearSightState
---@field data NearSightData
---@field hasSave boolean
---@field achievements table<string,boolean>
---@field persistence? boolean 调试运行可显式禁用所有文件访问。
local State = {}
local GardenRules = require("NearSightGardenRules")
State.__index = State
local SAVE_PATH = "nearsight-v018.json"
local PREFERENCES_PATH = "nearsight-preferences-v1.json"
State.achievementList={
    {id="first_voyage",title="第一次航行",detail="从主菜单出航，进入游戏。"},
    {id="read_map",title="纸上有风",detail="在船上翻看地图，点击出发进入林间。"},
    {id="enter_garden",title="花开画外",detail="从第八关穿过画门，进入温室。"},
}
local NAMES = {pen = "黑笔", key = "钥匙", rod = "钓竿", fish = "鱼"}
local TUTORIAL_ACTIONS = {"walk"}
local FLAGS = {
    "mapOpened", "penOwned", "keyCollected", "keyTaken", "gateOpened",
    "tavernDoorOpen", "tavernEntered", "inside", "tavernConversationActive", "penMounted", "departureUnlocked",
    "bridgeCrossed", "rodOwned", "fishObtained", "fishOwned", "catFed", "catWithGuard", "chapterComplete",
    "liliesCrossed", "portalEntered", "greenhouseEntered", "glassPresent", "flowerWilted",
}

---@param value any
---@param fallback number
---@return number
local function finite(value, fallback)
    if type(value) == "number" and value == value and math.abs(value) < math.huge then return value end
    return fallback
end
local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
local function validLevel(n) return type(n) == "number" and n >= 1 and n <= 9 and n % 1 == 0 end
local function at25(c) return State.Snap(c) == 25 and math.abs(c - 25) <= 0.05 + 1e-9 end

-- Learning is separate from story flags; only explicitly learned actions persist.
-- This narrow repair is safe while a story animation is still in progress.
local function repairTutorial(data)
    data.tutorialEnabled = data.tutorialEnabled ~= false
    data.lateHintsEnabled = data.lateHintsEnabled == true
    local previous = type(data.tutorialLearned) == "table" and data.tutorialLearned or {}
    local learned = {}
    for _, action in ipairs(TUTORIAL_ACTIONS) do
        if previous[action] == true then learned[action] = true end
    end
    data.tutorialLearned = learned
end

---@return NearSightState
function State.New()
    local self = setmetatable({}, State)
    self.achievements={}
    self:init()
    return self
end
function State:init()
    self.data = {
        schemaVersion = 18, layoutVersion = 19, reducedMotion = false, currentLevel = 1, lastSafePoint = {x = -3, y = 0, z = -2},
        tutorialEnabled = true, lateHintsEnabled = false, tutorialLearned = {},
        clarity = 100, cameraPose = {yaw = 0, zoom = 1}, inventory = {},
        bgmVolume = 100, sfxVolume = 100,
        levels = {l1 = {}, l2 = {}, l3 = {}, l4 = {hourAngle = 300}, l5 = {}, l6 = {}, l7={}, l8={}, l9={}},
    }
    GardenRules.Repair(self.data.levels.l8) GardenRules.Repair(self.data.levels.l9)
    self.hasSave = false
end
function State:Reset()
    local reduced = self.data and self.data.reducedMotion == true
    local muted = self.data and self.data.muted == true
    local tutorial = not self.data or self.data.tutorialEnabled ~= false
    local lateHints = self.data ~= nil and self.data.lateHintsEnabled == true
    self:init()
    self.data.reducedMotion = reduced
    self.data.muted = muted
    self.data.tutorialEnabled = tutorial
    self.data.lateHintsEnabled = lateHints
end
---@param n? number
---@return NearSightLevel
function State:Level(n)
    local level = n or self.data.currentLevel
    assert(validLevel(level), "NearSightState: level must be an integer in 1..9")
    return self.data.levels["l" .. math.floor(level)]
end
---@param n number
function State:SetLevel(n)
    assert(validLevel(n), "NearSightState: level must be an integer in 1..9")
    self.data.currentLevel = math.floor(n) -- 不迁移安全点，也不隐式保存。
end

-- 场景 ID 与存档键保持不变；只有旅程顺序和显示序号发生变化。
---@type table<number,number>
-- 旅程顺序：01瓶中船 → 02开门 → 03荷叶之间 → 04酒馆 → 05港口 → 06石桥 → 07守卫 → 08画园 → 09温室。
local ROUTE_INDEX = {[0]=0,[1]=1,[2]=2,[7]=3,[3]=4,[4]=5,[5]=6,[6]=7,[8]=8,[9]=9}
---@type table<number,number>
local ROUTE_NEXT = {[0]=1,[1]=2,[2]=7,[7]=3,[3]=4,[4]=5,[5]=6,[6]=8,[8]=9}

---@param level number
---@return number
function State.RouteIndex(level)
    return ROUTE_INDEX[level] or 0
end

---@param level number
---@return number
function State:NextLevel(level)
    if level == 6 then
        -- 旧档已在古堡，先补未走过的荷塘；新旅程此前已经过荷塘。
        return self:Level(7).liliesCrossed and 8 or 7
    elseif level == 7 then
        -- 新旅程荷塘是第三关，出口坐船前往小镇酒馆；
        -- 旧档补走荷塘时直接接回尚未完成的内容，不倒退重做桥和喂猫。
        if not self:Level(3).tavernEntered then return 3 end
        if self:Level(6).chapterComplete then return 8 end
        if self:Level(5).bridgeCrossed then return 6 end
        return 5
    end
    return ROUTE_NEXT[level] or 0
end

---@param level number
---@return number
function State:ResumeLevel(level)
    if level == 6 and self:Level(6).chapterComplete then return self:NextLevel(6) end
    return level
end
---@param id string
---@return boolean
function State:Has(id)
    for _, item in ipairs(self.data.inventory) do if item == id then return true end end
    return false
end
---@param id string
function State:Add(id)
    if type(id) == "string" and id ~= "" and not self:Has(id) then table.insert(self.data.inventory, id) end
end
---@param id string
function State:Remove(id)
    for i = #self.data.inventory, 1, -1 do
        if self.data.inventory[i] == id then table.remove(self.data.inventory, i) end
    end
end
---@return {id:string,name:string}[]
function State:Inventory()
    local items = {}
    for _, id in ipairs(self.data.inventory) do items[#items + 1] = {id = id, name = NAMES[id] or id} end
    return items
end

-- 只有港口小满的图片对话可以发笔；重复点击和已安装状态不重复发放。
function State:TakePen(who, band)
    local flags=self:Level(4)
    if self.data.currentLevel~=4 or who~="daughterHarbor" or not at25(band)
        or flags.penOwned or flags.penMounted or self:Has("pen") then return false end
    flags.penOwned=true
    self:Add("pen")
    return true
end

function State:Repair()
    if type(self.data) ~= "table" then self:init() end
    local d = self.data
    d.schemaVersion = 18
    d.currentLevel = validLevel(d.currentLevel) and math.floor(d.currentLevel) or 1
    d.clarity = State.Snap(finite(d.clarity, 100))
    d.reducedMotion = d.reducedMotion == true
    d.muted = d.muted == true
    repairTutorial(d)
    local p = type(d.lastSafePoint) == "table" and d.lastSafePoint or {x = -3, y = 0, z = -2}
    d.lastSafePoint = {x = finite(p.x, -3), y = finite(p.y, 0), z = finite(p.z, -2)}
    local pose = type(d.cameraPose) == "table" and d.cameraPose or {yaw = 0, zoom = 1}
    d.cameraPose = {yaw = finite(pose.yaw, 0) % 360, zoom = finite(pose.zoom, 1), facing=type(pose.facing)=="number" and finite(pose.facing,0) or nil}
    if d.cameraPose.zoom <= 0 then d.cameraPose.zoom = 1 end
    if type(d.levels) ~= "table" then d.levels = {} end
    for n = 1, 9 do
        local key = "l" .. n
        if type(d.levels[key]) ~= "table" then d.levels[key] = {} end
        local level = d.levels[key]
        for _, flag in ipairs(FLAGS) do
            if level[flag] ~= nil then level[flag] = level[flag] == true end
        end
    end
    GardenRules.Repair(d.levels.l8) GardenRules.Repair(d.levels.l9)
    local oldInventory = type(d.inventory) == "table" and d.inventory or {}
    d.inventory = {}
    for _, id in ipairs(oldInventory) do self:Add(id) end
    local l1, l2, l4, l6 = self:Level(1), self:Level(2), self:Level(4), self:Level(6)
    -- 兼容旧版已进入酒馆的存档；是否在室内由恢复后的实际位置确定。
    local l3 = self:Level(3)
    if l3.tavernEntered then l3.tavernDoorOpen = true end
    l4.hourAngle = finite(l4.hourAngle, 300) % 360
    if l4.penMounted or l4.penOwned or l1.penOwned or self:Has("pen") then
        -- 旧档已获得的笔继续保留，新领取记录归港口所有。
        l4.penOwned = true
        if l4.penMounted then self:Remove("pen") else self:Add("pen") end
    end
    if l2.gateOpened or l2.keyCollected or l2.keyTaken or self:Has("key") then
        l2.keyCollected, l2.keyTaken = true, true
        if l2.gateOpened then self:Remove("key") else self:Add("key") end
    end
    if l6.rodOwned or self:Has("rod") then l6.rodOwned = true; self:Add("rod") end
    -- 先存逻辑再演动画：喂猫后读档可直接恢复到陪伴及开门的最终状态。
    if l6.catFed or l6.catWithGuard or l6.gateOpened then
        l6.catFed, l6.catWithGuard, l6.gateOpened = true, true, true
        l6.fishObtained, l6.fishOwned = true, false
        self:Remove("fish")
    elseif l6.fishObtained or l6.fishOwned or self:Has("fish") then
        l6.fishObtained, l6.fishOwned = true, true
        self:Add("fish")
    end
    -- 不根据当前关卡/机关状态推断 l5.bridgeCrossed；只有主线程安全到岸才能置 true。
end

---@return boolean
function State:Load()
    if self.persistence == false then return false end
    local result
    for _,path in ipairs({SAVE_PATH,SAVE_PATH..".bak"}) do
        local file
        local ok,data=pcall(function()
            if not fileSystem:FileExists(path) then return nil end
            file=File(path,FILE_READ)
            assert(file and file:IsOpen())
            return cjson.decode(file:ReadString())
        end)
        if file then pcall(function() file:Dispose() end) end
        if ok and type(data)=="table" and data.schemaVersion==18 and validLevel(data.currentLevel) then
            result=data
            self.recoveredBackup=path~=SAVE_PATH
            break
        end
    end
    if not result then return false end
    local candidate = State.New()
    candidate.data = result
    candidate:Repair()
    self.data, self.hasSave = candidate.data, true
    print("[NearSightState] 已读取 " .. SAVE_PATH .. "，关卡=" .. self.data.currentLevel)
    return true
end
---@return boolean
function State:Save()
    repairTutorial(self.data)
    if self.persistence == false then self.hasSave = true; return true end
    -- 编码先于打开文件，编码失败不能截断已有存档；失败不改变 hasSave。
    -- 此处不做完整 Repair：存下主线程的中间逻辑状态，避免喂食动画期间提前开门。
    local encoded, payload = pcall(function() return cjson.encode(self.data) end)
    if not encoded then print("[NearSightState] 存档编码失败：" .. tostring(payload)); return false end
    ---@type File?
    local file = nil
    local ok, err = pcall(function()
        local temp=SAVE_PATH..".tmp"
        file = File(temp, FILE_WRITE)
        assert(file and file:IsOpen(), "cannot open save for writing")
        assert(file:WriteString(payload), "save write failed")
        file:Flush()
        file:Close()
        file:Dispose()
        file=File(temp,FILE_READ)
        assert(file:IsOpen() and file:ReadString()==payload,"save verification failed")
        file:Close()
        if fileSystem:FileExists(SAVE_PATH) then
            local backup=SAVE_PATH..".bak"
            if self.recoveredBackup then
                assert(fileSystem:Delete(SAVE_PATH))
            else
                if fileSystem:FileExists(backup) then assert(fileSystem:Delete(backup)) end
                assert(fileSystem:Rename(SAVE_PATH,backup),"backup failed")
            end
        end
        assert(fileSystem:Rename(temp,SAVE_PATH),"save commit failed")
    end)
    if file then pcall(function() file:Dispose() end) end
    if not ok then print("[NearSightState] 保存失败：" .. tostring(err)); return false end
    self.recoveredBackup=false
    self.hasSave = true
    print("[NearSightState] 已保存 " .. SAVE_PATH .. "，关卡=" .. self.data.currentLevel)
    return true
end

-- Menu preferences have their own file: changing a setting must not create a
-- journey, overwrite its checkpoint, or enable Continue on a first launch.
---@return boolean
function State:LoadPreferences()
    if self.persistence == false then return false end
    ---@type File?
    local file = nil
    local ok, result = pcall(function()
        if not fileSystem:FileExists(PREFERENCES_PATH) then return nil end
        file = File(PREFERENCES_PATH, FILE_READ)
        assert(file and file:IsOpen(), "cannot open preferences for reading")
        local text = file:ReadString()
        file:Close()
        return cjson.decode(text)
    end)
    if file then pcall(function() file:Dispose() end) end
    if not ok then print("[NearSightState] 设置读取失败：" .. tostring(result)); return false end
    if type(result) ~= "table" or result.schemaVersion ~= 1
        or type(result.reducedMotion) ~= "boolean" or type(result.muted) ~= "boolean" then return false end
    self.data.reducedMotion, self.data.muted = result.reducedMotion, result.muted
    self.data.tutorialEnabled = result.tutorialEnabled ~= false
    self.data.lateHintsEnabled = result.lateHintsEnabled == true
    self.data.bgmVolume = type(result.bgmVolume) == "number"
        and math.max(0, math.min(100, math.floor(result.bgmVolume))) or 100
    self.data.sfxVolume = type(result.sfxVolume) == "number"
        and math.max(0, math.min(100, math.floor(result.sfxVolume))) or 100
    if type(result.achievements)=="table" then
        for _,a in ipairs(State.achievementList) do
            if result.achievements[a.id]==true then self.achievements[a.id]=true end
        end
    end
    return true
end

---@return boolean
function State:SavePreferences()
    if self.persistence == false then return true end
    local encoded, payload = pcall(function()
        return cjson.encode({schemaVersion = 1, reducedMotion = self.data.reducedMotion == true,
            muted = self.data.muted == true, tutorialEnabled = self.data.tutorialEnabled ~= false,
            lateHintsEnabled = self.data.lateHintsEnabled == true, achievements=self.achievements,
            bgmVolume = self.data.bgmVolume or 100, sfxVolume = self.data.sfxVolume or 100})
    end)
    if not encoded then print("[NearSightState] 设置编码失败：" .. tostring(payload)); return false end
    ---@type File?
    local file = nil
    local ok, err = pcall(function()
        file = File(PREFERENCES_PATH, FILE_WRITE)
        assert(file and file:IsOpen(), "cannot open preferences for writing")
        assert(file:WriteString(payload), "preferences write failed")
        file:Flush()
        file:Close()
    end)
    if file then pcall(function() file:Dispose() end) end
    if not ok then print("[NearSightState] 设置保存失败：" .. tostring(err)); return false end
    return true
end

function State:UnlockAchievement(id)
    if self.achievements[id] then return false end
    self.achievements[id]=true
    if self:SavePreferences() then return true end
    self.achievements[id]=nil
    return false
end

---@param c number
---@return number
function State.Snap(c) return math.floor((clamp(finite(c, 100), 0, 100) + 12.5) / 25) * 25 end
---@param c number
---@return number
function State.BottleAlpha(c) return clamp(finite(c,75)/75,0,1)^1.6 end
---@param w number
---@param h number
---@param c number
---@return integer width
---@return integer height
function State.SampleSize(w, h, c)
    local b = 2 ^ (4 * (1 - clamp(finite(c, 100), 0, 100) / 100))
    return math.max(1, math.ceil(finite(w, 1) / b)), math.max(1, math.ceil(finite(h, 1) / b))
end
---@param a number
---@param b number
---@return number
function State.AngleDistance(a, b)
    if finite(a, math.huge) == math.huge or finite(b, math.huge) == math.huge then return math.huge end
    return math.abs((a - b + 180) % 360 - 180)
end
---@param penMounted boolean
---@param c number
---@param angle number
---@param stable number
---@param released boolean
---@return boolean
function State.ClockReady(penMounted, c, angle, stable, released)
    return penMounted == true and at25(c) and State.AngleDistance(angle, 90) <= 7
        and finite(stable, 0) >= 0.25 and released == true
end

---@param who string
---@param band number
---@param flags table
---@param cycle? number 同一角色反复交谈的轮换序号，从 1 开始。
---@return NearSightDialogue
function State.Dialogue(who, band, flags, cycle)
    flags = flags or {}
    local b = State.Snap(band)
    ---@type NearSightDialogue
    local d = {title = ({patron = "酒客甲", patronB = "酒客乙", guard = "守卫", cat = "小猫", boat = "船", ticketClerk = "售票员"})[who] or who, text = ""}
    if b==0 then
        d.symbol=(who=="voyager" or who=="cat") and "？"
            or (who=="patronB" or flags.gateOpened or flags.departureUnlocked) and "！" or "……"
        return d
    end
    if who=="daughterHarbor" then
        d.title="小满"
        if b==25 then
            d.imageText="黑笔"
            if not flags.penOwned and not flags.penMounted then d.action,d.actionText="takePen","点击领取黑笔" end
        elseif b==50 then d.text="可以记录下来。"
        else d.text="实在不记得的话，可以记录下来。" end
        if b==100 then d.thought="这是第几次问我呢？" end
    elseif who=="daughterGarden" then
        d.title="小满"
        if b==25 then d.imageText="童年小椅子"
        elseif b==50 then d.text="我的画还在呀。"
        else d.text="你怎么又翻出来了这些画。" end
        if b==100 then d.thought="小时候瞎画的，下次得偷偷丢了。" end
    elseif who=="motherGarden" then
        local inBloom=(flags.flowerCycles or 0)>=3
        d.title="妈妈"
        -- 反复交谈轮换台词；花满之后换成旅途归来的关心话。
        local chat = inBloom and {
            "记得吃饭，别总是忙忘了。",
            "你也老了，看起来比我还老。",
            "你遇到了什么故事，能讲给我听吗？",
        } or {
            "鞋上又沾泥了？刚才跑到哪儿去了？",
            "你父亲？他还在外面捕鱼，你以后可别干这个活。",
            "好了好了，我也想你。",
        }
        if b==25 then d.imageText=inBloom and "船头的太阳" or "花园小花"
        elseif b==50 then d.text=inBloom and "给太阳留的？" or "瞧这一脚泥。"
        else d.text=chat[((cycle or 1)-1)%#chat+1] end
    elseif who=="voyager" then
        if b>=75 then d.text="沿地图的路线，\n先去林间。"
        elseif b==50 then d.text="下一站，林间。"
        else d.imageText,d.action="林间树木","forest" end
        if b==100 then d.thought="林间的路，会通向哪里呢？" end
    elseif who == "cat" then
        if b == 25 then d.imageText = flags.catFed and "满足的小猫" or "一条小鱼" else d.text = "喵" end
    elseif who == "patron" then
        if b >= 75 then d.text = "去港口吧。\n赶下午三点的船。"
        elseif b == 50 then d.text = "我们一会儿去港口。"
        elseif b == 25 then d.imageText, d.action, d.actionText = "海边码头 · 帆船 · 售票亭", "harbor", "前往港口"
        else d.text = "……" end
        if b == 100 then d.thought = "希望这次能准时出发。" end
    elseif who == "patronB" then
        if b == 25 then d.imageText = "酒杯" elseif b == 0 then d.text = "……" else d.text = "好，一起去。" end
    elseif who == "guard" then
        local opened = flags.gateOpened == true
        if b >= 75 then d.text = opened and "谢谢你，进去吧。" or "古堡不欢迎外来者。\n请回吧。"
        elseif b == 50 then d.text = opened and "请进。" or "不欢迎外来者。"
        elseif b == 25 then d.imageText = opened and "守卫与小猫依偎" or "关闭的门与拒绝手势"
        else d.text = opened and "！" or "……" end
        if b == 100 then d.thought = opened and "原来有人陪着，会这么开心。" or "一个人好孤独，真想摸摸小猫。" end
    elseif who == "ticketClerk" then
        -- Temporary harbor conversation; no inventory, destination or progress gate.
        if b>=75 then d.text=flags.departureUnlocked and "船已经靠好了。\n沿码头去登船吧。" or "下午三点开船。\n先在码头歇会儿吧。"
        elseif b==50 then d.text=flags.departureUnlocked and "可以登船了。" or "下午三点开船。"
        elseif b==25 then d.imageText="海边码头 · 帆船 · 售票亭" end
        if b==100 then d.thought="希望大家都能赶上船。" end
    elseif who == "boat" then
        if not flags.departureUnlocked then
            if b==25 then d.imageText="缺少时针的钟" else d.text = "还没到出发的时候，钟上缺了一根时针。" end
        elseif b >= 75 then d.text = "开船了，我们出发去古堡岛。"
        elseif b == 50 then d.text = "开船了！"
        elseif b == 25 then d.imageText, d.action, d.actionText = "海上的古堡岛", "castle", "前往古堡岛"
        else d.text = "！" end
    end
    return d -- 未使用的可选字段为 nil，避免空字符串在 Lua 中被当作 true。
end

---@return integer count
function State.SelfTest()
    local count = 0
    local function check(value, message) assert(value, message); count = count + 1 end
    local bands = {0, 25, 50, 75, 100}
    for _, b in ipairs(bands) do check(State.Snap(b) == b, "five bands") end
    for _, boundary in ipairs({12.5, 37.5, 62.5, 87.5}) do
        check(State.Snap(boundary) == boundary + 12.5, "midpoint chooses clearer band")
        check(State.Snap(boundary - 0.001) == boundary - 12.5, "below boundary")
    end
    check(State.Snap(-1) == 0 and State.Snap(101) == 100, "snap clamps")
    local sizes = {{120, 68}, {240, 135}, {480, 270}, {960, 540}, {1920, 1080}}
    for i, b in ipairs(bands) do
        local w, h = State.SampleSize(1920, 1080, b)
        local size = sizes[i] or {}
        check(w == size[1] and h == size[2], "sample size")
        for _, fed in ipairs({false, true}) do
            local cat = State.Dialogue("cat", b, {catFed = fed})
            check(b==0 and cat.symbol=="？" or b == 25 and cat.imageText == (fed and "满足的小猫" or "一条小鱼") or b>=50 and cat.text == "喵", "cat clarity presentation")
            check(cat.thought == nil and cat.action == nil, "cat has no thought or destination")
        end
        for _, unlocked in ipairs({false, true}) do
            local boat = State.Dialogue("boat", b, {departureUnlocked = unlocked})
            check(boat.thought == nil, "boat never thinks")
            check((boat.action == "castle") == (unlocked and b == 25), "boat destination gate")
        end
    end
    -- 妈妈的反复交谈：花满前后各轮换三句，图片档不受轮换影响。
    local preBloom = {flowerCycles = 0}
    local bloomed = {flowerCycles = 3}
    check(State.Dialogue("motherGarden", 75, preBloom, 1).text == "鞋上又沾泥了？刚才跑到哪儿去了？", "mother first chat")
    check(State.Dialogue("motherGarden", 75, preBloom, 2).text == "你父亲？他还在外面捕鱼，你以后可别干这个活。", "mother second chat")
    check(State.Dialogue("motherGarden", 75, preBloom, 5).text == "你父亲？他还在外面捕鱼，你以后可别干这个活。", "mother chat wraps")
    check(State.Dialogue("motherGarden", 75, bloomed, 1).text == "记得吃饭，别总是忙忘了。", "bloom first chat")
    check(State.Dialogue("motherGarden", 75, bloomed, 3).text == "你遇到了什么故事，能讲给我听吗？", "bloom third chat")
    check(State.Dialogue("motherGarden", 25, preBloom, 2).imageText == "花园小花", "mother picture ignores chat cycle")
    -- 旅程顺序：开门后先到荷塘，荷塘坐船回小镇；旧档补塘仍接回未完成的关卡。
    local route = State.New()
    check(route:NextLevel(2) == 7 and route:NextLevel(7) == 3, "gate leads to lilies then tavern")
    route:Level(3).tavernEntered = true
    check(route:NextLevel(7) == 5, "legacy lilies resumes at bridge")
    route:Level(5).bridgeCrossed = true
    check(route:NextLevel(7) == 6, "legacy lilies resumes at guard")
    route:Level(6).chapterComplete = true
    check(route:NextLevel(7) == 8, "legacy lilies resumes at easel")
    check(route:NextLevel(6) == 7, "legacy guard completes lilies first")
    route:Level(7).liliesCrossed = true
    check(route:NextLevel(6) == 8, "new route guard goes straight to easel")
    for _,who in ipairs({"voyager","patron","patronB","guard","cat","boat"}) do
        for _,b in ipairs({0,25}) do
            local d=State.Dialogue(who,b,{departureUnlocked=true})
            check(d.text=="" and d.thought==nil,"low clarity never contains words")
            check(b==25 and d.imageText~=nil or b==0 and d.symbol~=nil and d.action==nil,"picture or noninteractive symbol")
        end
    end
    check(State.BottleAlpha(0) == 0 and State.BottleAlpha(75) == 1 and State.BottleAlpha(25)>0, "bottle fades into sea at zero")
    check(State.AngleDistance(359, 1) == 2 and State.AngleDistance(-10, 350) == 0, "wrapped angles")
    check(not State.ClockReady(true, 25, 60, 1, true) and not State.ClockReady(true, 25, 120, 1, true), "wrong clock hours")
    check(not State.ClockReady(false, 25, 90, 1, true) and not State.ClockReady(true, 75, 90, 1, true), "clock pen and clarity")
    check(State.ClockReady(true, 25, 90, 0.25, true), "clock ready")
    local s = State.New()
    s:Add("key"); s:Add("key")
    local keyItem = s:Inventory()[1] or {id = "", name = ""}
    check(#s.data.inventory == 1 and keyItem.name == "钥匙", "unique inventory")
    s:Level(2).gateOpened = true; s:Repair()
    check(not s:Has("key") and s:Level(2).keyTaken and s:Level(2).keyCollected, "key consumed once")
    s:Level(1).penOwned = true; s:Repair()
    check(s:Has("pen"), "pen retained")
    s:Level(4).penMounted = true; s:Repair()
    check(not s:Has("pen"), "mounted pen not in bag")
    s:Level(6).rodOwned, s:Level(6).fishObtained = true, true; s:Repair()
    check(s:Has("rod") and s:Has("fish") and s:Level(6).fishOwned, "fishing inventory restored")
    s:Level(6).catFed = true; s:Repair(); s:Repair()
    check(not s:Has("fish") and s:Level(6).fishOwned == false, "fed cat consumes fish idempotently")
    check(s:Level(6).catWithGuard and s:Level(6).gateOpened, "interrupted cat animation repaired")
    check(s:Level(5).bridgeCrossed == nil and not s.hasSave, "no invented crossing or save")
    s:Reset(); s:Level(6).gateOpened = true; s:Repair()
    check(s:Level(6).catFed and s:Level(6).catWithGuard, "open gate restores cat")
    s:Reset()
    check(s.data.currentLevel == 1 and #s.data.inventory == 0 and not s.hasSave, "reset is memory only")
    local tutorial = State.New()
    check(tutorial.data.tutorialEnabled == true and tutorial.data.lateHintsEnabled == false
        and next(tutorial.data.tutorialLearned) == nil, "new journey enables early tutorial only without learned actions")
    local raw = tutorial.data --[[@as table]]
    raw.tutorialEnabled, raw.lateHintsEnabled, raw.tutorialLearned = nil, nil, nil
    tutorial:Repair()
    check(raw.tutorialEnabled == true and raw.lateHintsEnabled == false
        and next(raw.tutorialLearned) == nil, "legacy journey defaults early tutorial on and late hints off")
    raw.tutorialEnabled = false
    raw.tutorialLearned = {walk = true, gateOpened = true, unknown = true}
    tutorial:Repair()
    check(raw.tutorialEnabled == false and raw.tutorialLearned.walk == true
        and raw.tutorialLearned.gateOpened == nil and raw.tutorialLearned.unknown == nil
        and tutorial:Level(2).gateOpened == nil, "learned whitelist stays separate from story")
    for _, invalid in ipairs({false, 1, "true", {}}) do
        raw.tutorialLearned = {walk = invalid}
        tutorial:Repair()
        check(next(raw.tutorialLearned) == nil, "only literal true means learned")
    end
    raw.tutorialEnabled, raw.lateHintsEnabled, raw.tutorialLearned = "false", "true", "walk"
    tutorial:Repair()
    check(raw.tutorialEnabled == true and raw.lateHintsEnabled == false
        and next(raw.tutorialLearned --[[@as table]]) == nil, "malformed tutorial fields use safe defaults")
    tutorial.data.tutorialEnabled, tutorial.data.reducedMotion, tutorial.data.muted = false, true, true
    tutorial.data.tutorialLearned.walk = true
    tutorial:Reset()
    check(tutorial.data.tutorialEnabled == false and tutorial.data.reducedMotion and tutorial.data.muted
        and next(tutorial.data.tutorialLearned) == nil, "new journey preserves preferences but resets learned actions")
    tutorial.persistence = false
    tutorial:Level(6).catFed = true
    raw = tutorial.data --[[@as table]]
    raw.tutorialLearned = {walk = true, unknown = true}
    tutorial:Save()
    check(raw.tutorialLearned.walk == true and raw.tutorialLearned.unknown == nil
        and tutorial:Level(6).catWithGuard ~= true and tutorial:Level(6).gateOpened ~= true,
        "save filters tutorial without completing active story animation")
    for _, early in ipairs({false, true}) do
        for _, late in ipairs({false, true}) do
            tutorial.data.tutorialEnabled, tutorial.data.lateHintsEnabled = early, late
            tutorial:Repair()
            check(tutorial.data.tutorialEnabled == early and tutorial.data.lateHintsEnabled == late,
                "early tutorial and late hints repair independently")
            tutorial:Reset()
            check(tutorial.data.tutorialEnabled == early and tutorial.data.lateHintsEnabled == late,
                "new journey preserves independent hint preferences")
        end
    end
    return count
end

return State
