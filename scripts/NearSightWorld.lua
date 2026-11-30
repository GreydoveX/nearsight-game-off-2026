local SeaBackdrop = require("NearSightSea")
-- 《近视》温润陶土微缩场景，沿用 scaffold-3d-scene 的初始化范式。
-- 美术模块不接管输入、UI、保存、事件订阅或 viewport；所有更新由 main 显式驱动。
local Art = require "NearSightArt"
local Tavern = require("NearSightTavern")
local Maps = require("NearSightMaps")
local PixelMap = require("NearSightMap")
local BottleWater = require("NearSightBottleWater")
local Garden = require("NearSightGarden")
local Story = require("NearSightStory")
local Locomotion = require("NearSightLocomotion")
local CatRig = require("NearSightCat")
local TownPeople = require("NearSightTavernPeople")
local FamilyArt = require("NearSightFamilyArt")
local World = {}
World.__index = World

---@class NearSightHotspot
---@field id string
---@field name string
---@field position Vector3 世界坐标锚点，不依赖可见模型的包围盒。
---@field node Node
---@field radius number 米；main 投影锚点后处理交互。
---@field approach Vector3 世界坐标下安全的脚底接近点，鱼点使用岸边位置。
---@field family? boolean
---@field obstacleBounds? BoundingBox
---@class NearSightRect
---@field x1 number
---@field x2 number
---@field z1 number
---@field z2 number
---@field y? number
---@class NearSightGuardPose
---@field hip Node
---@field arm Node
---@field upper Node
---@field fore Node
---@field hand Node
---@field staff Node
---@field grip Node
---@field upperLength number
---@field foreLength number
---@field contactError number

local PALETTE = {
    stone = {0.94, 0.85, 0.70}, cream = {1.0, 0.92, 0.77},
    cliff = {0.73, 0.77, 0.59}, grass = {0.60, 0.71, 0.34},
    leaves = {0.46, 0.63, 0.28}, teal = {0.22, 0.40, 0.37},
    sea = {0.35, 0.57, 0.53}, foam = {0.65, 0.86, 0.74},
    roof = {0.96, 0.49, 0.29}, orange = {0.97, 0.49, 0.28},
    wood = {0.64, 0.40, 0.20}, sand = {0.94, 0.82, 0.61},
    skin = {0.94, 0.76, 0.55}, ink = {0.20, 0.22, 0.18},
    gold = {0.98, 0.70, 0.26}, paper = {1.0, 0.96, 0.86},
    cat = {0.82, 0.72, 0.52}, wine = {0.47, 0.37, 0.26},
}

---@param rgb number[]
---@param alpha? number
---@return Material
local function MakeMaterial(rgb, alpha)
    local material = Material:new()
    local technique = alpha and "Techniques/PBR/PBRNoTextureAlpha.xml"
        or "Techniques/PBR/PBRNoTexture.xml"
    material:SetTechnique(0, cache:GetResource("Technique", technique))
    local red, green, blue = rgb[1] or 0, rgb[2] or 0, rgb[3] or 0
    material:SetShaderParameter("MatDiffColor", Variant(Color(red, green, blue, alpha or 1)))
    material:SetShaderParameter("Metallic", Variant(0.0))
    material:SetShaderParameter("Roughness", Variant(alpha and 0.28 or 0.82))
    return material
end

---@param parent Node
---@param name string
---@param position Vector3
---@return Node
local function Group(parent, name, position)
    local node = parent:CreateChild(name)
    node.position = position
    return node
end

-- 地面、台阶、行走高度共用 v0.13 地图坐标；不可从高台侧面跨越。
-- 门的实体与通路同步启闭；完整石桥始终可走，海水不可走。
---@param node Node
local function SolidBox(node)
    local body = node:CreateComponent("RigidBody")
    body.mass = 0
    body.friction = 0.8
    local shape = node:CreateComponent("CollisionShape")
    shape:SetBox(Vector3(1, 1, 1))
end

---@param x number
---@param z number
---@param rect NearSightRect
---@return boolean
local function InRect(x, z, rect)
    return x >= rect.x1 and x <= rect.x2 and z >= rect.z1 and z <= rect.z2
end

function World.New()
    local self = setmetatable({}, World)
    self:init()
    return self
end

function World:init()
    self.scene = Scene() -- 实例强引用场景，避免局部 Scene 被 GC 提前回收。
    self.scene:CreateComponent("Octree")
    self.scene:CreateComponent("PhysicsWorld")
    self.cameraNode = self.scene:CreateChild("NearSightCamera")
    self.camera = self.cameraNode:CreateComponent("Camera")
    self.camera.orthographic = true
    self:SetViewSize(16)
    self.baseOrthoSize = 16
    self.camera.nearClip = 0.1
    self.camera.farClip = 120
    self.seaBackdrop = SeaBackdrop.New(self.cameraNode)
    self.root = self.scene:CreateChild("UnloadedLevel")
    ---@type Node|nil
    self.player = nil
    ---@type Node|nil
    self.boat = nil
    ---@type Node|nil
    self.bottle = nil
    ---@type Material[]
    self.bottleMaterials = {}
    self.storyEnding=nil --[[@as table?]]
    ---@type Color[]
    self.bottleColors = {}
    ---@type NearSightHotspot[]
    self.hotspots = {}
    ---@type table<string, Node>
    self.objects = {}
    ---@type table<string, boolean>
    self.flags = {}
    ---@type table<string, Material>
    self.materials = {}
    ---@type table<string, Model>
    self.models = {}
    ---@type NearSightRect[]
    self.walkRects = {}
    self.level = -1
    self.yaw = 0.0
    self.pitch = 32.0
    self.target = Vector3(0, 1, 0.3)
    self.spawn = Vector3(-3, 0, -2)
    self.time = 0.0
    self.movePulse = 0.0
    self.bottleAlpha = 1.0
    self.sailProgress = 0.0
    self.hourAngle = 0.0
    ---@type NearSightCatPose?
    self.catPose=nil
    self.catJourneyDuration=CatRig.JOURNEY_SECONDS
    self.catPetAmount=0
    ---@type NearSightGuardPose?
    self.guardPose=nil
    self.playerSpeed = 2.4
    self.bridgeNear = Vector3(-2.7, 0, 0)
    self.bridgeFar = Vector3(2.7, 0, 0.25)
    for name, rgb in pairs(PALETTE) do self.materials[name] = MakeMaterial(rgb) end
    self.models.box = cache:GetResource("Model", "Models/Box.mdl")
    self.models.sphere = cache:GetResource("Model", "Models/Sphere.mdl")
    self.models.cylinder = cache:GetResource("Model", "Models/Cylinder.mdl")
    -- 显式点云坐标就是引擎坐标，不翻转；凸包与三角截面模型跨关复用。
    self.models.rock = ConvexGeometry({
        Vector3(-0.5, -0.5, -0.35), Vector3(0.4, -0.5, -0.5),
        Vector3(0.5, -0.5, 0.4), Vector3(-0.4, -0.5, 0.5),
        Vector3(-0.25, 0.35, -0.2), Vector3(0.2, 0.5, 0.1),
        Vector3(-0.2, 0.25, 0.35),
    }):ToModel()
    self.models.roof = ExtrudeGeometry({
        Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0, 0.58),
    }, 1):ToModel()
    self.art = Art.New(self.materials, self.models)
    PixelMap.Preload()
    local lighting = self.scene:CreateChild("NearSightLightGroup")
    -- 独立柔光避免旧 Daytime 预设引用已缺失的 DaySpecularHDR.dds。
    local zone = lighting:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(-200, 200)
    zone.ambientSource = AMBIENT_COLOR
    zone.ambientColor = Color(0.70, 0.72, 0.70)
    if zone then
        zone.fogColor = Color(0.77, 0.83, 0.72)
        -- The camera-facing ocean must retain its palette at the far plane.
        zone.depthFogEnable = false
        zone.envTextureDiffIntensity = 0.64
        zone.envTextureSpecIntensity = 0.08
    end
    local sunNode = lighting:CreateChild("WarmSun")
    sunNode.direction = Vector3(0.4, -1, 0.55)
    local sun = sunNode:CreateComponent("Light")
    sun.lightType = LIGHT_DIRECTIONAL
    if sun then
        sun.color = Color(1, 0.97, 0.91)
        -- 暖白侧光保留陶土与石材层次，避免高光裁白。
        sun.brightness = 1.10
        sun.castShadows = true
        sun.shadowBias = BiasParameters(0.0005, 0.55)
        sun.shadowIntensity = 0.20
    end
    self:SetYaw(0)
    self.zone = zone
    self.sun = sun
    print("[NearSightWorld] Scene, orthographic camera and texture-free warm lighting ready")
end

---@param parent Node
---@param name string
---@param kind string
---@param position Vector3
---@param size Vector3 内置 Box/Sphere/Cylinder 的原始包围盒均为精确1米。
---@param material string|Material
---@param solid? boolean
---@return Node
function World:Mesh(parent, name, kind, position, size, material, solid)
    local node = Group(parent, name, position)
    node.scale = size
    local model = node:CreateComponent("StaticModel")
    model.model = self.models[kind]
    if type(material) == "string" then
        model.material = self.materials[material]
    else
        model.material = material
    end
    model.castShadows = kind ~= "sphere" and name ~= "Sea"
    if solid then SolidBox(node) end
    return node
end

---@param parent Node
---@param name string
---@param a Vector3
---@param b Vector3
---@param width number
---@param material string|Material
---@return Node
function World:Beam(parent, name, a, b, width, material)
    local delta = b - a
    local node = self:Mesh(parent, name, "cylinder", (a + b) * 0.5,
        Vector3(width, delta:Length(), width), material)
    -- 圆柱的长轴是局部 Y，节点 direction 对应局部 Z，因此使用两向量旋转。
    node.rotation = Quaternion(Vector3.UP, delta:Normalized())
    return node
end

---@param id string
---@param name string
---@param position Vector3
---@param node Node
---@param radius? number
---@param approach? Vector3
---@return NearSightHotspot
function World:Hotspot(id, name, position, node, radius, approach)
    local hotspot = {
        id = id, name = name, position = position, node = node, radius = radius or 0.7,
        approach = approach or Vector3(position.x, 0, position.z - 0.65),
    }
    self.hotspots[#self.hotspots + 1] = hotspot
    return hotspot
end

---The model's foot origin, signed yaw and baked mesh bounds stay together
---even on the first frame while Maker is streaming the rendered model.
---@param kind string
---@param id string
---@param label string
---@param position Vector3
---@param yaw number
---@param approach Vector3
function World:PlaceFamilyMember(kind, id, label, position, yaw, approach)
    local node, localBounds = FamilyArt.Build(self, self.root, kind)
    node.position = position
    node.rotation = Quaternion(0, yaw, 0)
    local hotspot = self:Hotspot(id, label, node:LocalToWorld(Vector3(0, 1.46, -.13)), node, .8, approach)
    hotspot.family = true
    hotspot.obstacleBounds = localBounds:Transformed(node.worldTransform)
end

---@param parent Node
---@param name string
---@param position Vector3
---@param coat? string
---@param hat? boolean
---@return Node
function World:Person(parent, name, position, coat, hat)
    return self.art:Person(parent, name, position, coat, hat)
end

---@param x number
---@param z number
---@param width? number
---@return Node
function World:House(x, z, width)
    local w = width or 1.7
    local house = Group(self.root, "HarbourCottage", Vector3(x, 0, z))
    self:Mesh(house, "Walls", "box", Vector3(0, 0.75, 0), Vector3(w, 1.5, 1.5), "plaster")
    self.art:Roof(house, Vector3(0, 1.54, 0), w + 0.38, 1.88, 0.57)
    self:Mesh(house, "OliveSkirting", "box", Vector3(0, 0.22, 0), Vector3(w+0.025,0.30,1.525), "grass")
    self:Mesh(house, "Door", "box", Vector3(-0.3, 0.48, -0.76), Vector3(0.42, 0.96, 0.05), "teal")
    self.art:Window(house, Vector3(0.4, 0.91, -0.78), 0.32, 0.39)
    self:Mesh(house, "DoorKnob", "box", Vector3(-0.18, 0.47, -0.80), Vector3(0.045, 0.045, 0.04), "gold")
    return house
end

---@param position Vector3
---@param yaw number
---@return Node
function World:Gate(position,yaw)
    local gate=Group(self.root,"GateFrame",position) gate.rotation=Quaternion(0,yaw,0)
    local width=self.level==2 and 2 or 3
    local pivot=Group(gate,"GateHinge",Vector3(-width/2,0,0))
    if self.level==2 then
        for _,x in ipairs({-1.25,1.25}) do self:Mesh(gate,"TimberPost","box",Vector3(x,1,0),Vector3(.35,2,.35),"timber") end
        for i=0,4 do
            local h=1.6+(2-math.abs(i-2))*.22
            self:Mesh(pivot,"SteppedDoorBoard","box",Vector3(.2+i*.4,h/2,0),Vector3(.39,h,.25),"timberLight")
        end
    else
        for _,x in ipairs({-2.3,2.3}) do self:Mesh(gate,"ThickGatePier","box",Vector3(x,2.05,.25),Vector3(1.6,4.1,1.05),"cream") end
        self:Mesh(gate,"GateLintel","box",Vector3(0,3.95,.25),Vector3(6.2,.85,1.05),"cream")
        for _,x in ipairs({-1.35,1.35}) do self:Mesh(gate,"ArchLowerStep","box",Vector3(x,3.4,.25),Vector3(.3,1.4,1.05),"cream") end
        for _,x in ipairs({-1.05,1.05}) do self:Mesh(gate,"ArchUpperStep","box",Vector3(x,3.6,.25),Vector3(.3,1,1.05),"cream") end
        for _,x in ipairs({-1.95,1.95}) do self:Mesh(gate,"TwoBroadBattlements","box",Vector3(x,4.75,.25),Vector3(1.3,.75,1.05),"cream") end
        self:Mesh(pivot,"TealDoubleDoor","box",Vector3(1.5,1.4,.24),Vector3(3,2.8,.24),"teal")
        self:Mesh(pivot,"DoorArchStep","box",Vector3(1.5,2.95,.24),Vector3(2.4,.3,.24),"teal")
        self:Mesh(pivot,"DoorArchTop","box",Vector3(1.5,3.25,.24),Vector3(1.8,.3,.24),"teal")
        self:Mesh(pivot,"CenterSeam","box",Vector3(1.5,1.7,.105),Vector3(.025,3.4,.025),"timberDark")
    end
    local barrier=Group(gate,"GateCollision",Vector3(0,1,0)) barrier.scale=Vector3(width,2,.3) SolidBox(barrier)
    self.objects.gatePivot,self.objects.gateBarrier,self.objects.gate=pivot,barrier,gate
    if self.level==2 then
        local lock=Group(pivot,"BrassLock",Vector3(width-.18,.98,-.21))
        self:Mesh(lock,"LockBody","box",Vector3.ZERO,Vector3(.23,.24,.12),"gold")
        self:Mesh(lock,"KeyHole","box",Vector3(0,-.015,-.065),Vector3(.035,.075,.015),"timberDark")
        local shackle=Group(lock,"LockShackle",Vector3(0,.12,0))
        for _,x in ipairs({-.075,.075}) do self:Mesh(shackle,"ShackleSide","box",Vector3(x,.06,0),Vector3(.035,.13,.04),"gold") end
        self:Mesh(shackle,"ShackleTop","box",Vector3(0,.125,0),Vector3(.18,.035,.04),"gold")
        self:Mesh(pivot,"LatchPlate","box",Vector3(width-.18,1.12,-.14),Vector3(.38,.1,.05),"timberDark")
        self.objects.gateLock,self.objects.lockShackle=lock,shackle
        local key=Group(self.root,"KeyInHand",Vector3.ZERO)
        self:Mesh(key,"SmallKeyStem","box",Vector3(0,0,.075),Vector3(.025,.025,.18),"gold")
        for _,x in ipairs({-.045,.045}) do self:Mesh(key,"KeyBowSide","box",Vector3(x,0,-.035),Vector3(.025,.025,.10),"gold") end
        for _,z in ipairs({-.08,.01}) do self:Mesh(key,"KeyBowEnd","box",Vector3(0,0,z),Vector3(.11,.025,.025),"gold") end
        self:Mesh(key,"KeyTooth","box",Vector3(.03,0,.14),Vector3(.07,.025,.025),"gold")
        key:SetEnabledRecursive(false) self.objects.unlockKey=key
    end
    return gate
end

---@param parent Node
---@param position Vector3
---@return Node
function World:Boat(parent, position)
    return self.art:Boat(parent, position)
end

-- Terrain and route heights are built from the approved v0.13 map, not separate flat floors.
function World:MapPoint(id, offset)
    local p=assert(self.map.objects[id],"Missing map point "..id)
    return Vector3(p.x,p.y+(offset or 0),p.z)
end
function World:MapPlatforms()
    ---@type number[]
    self.groundLevels={0}
    self.walkRects,self.stairs={},{ }
    for _,r in ipairs(self.map.platforms) do
        if r.tier~="water" and not (self.level==1 and r.name=="船体") then
            self.walkRects[#self.walkRects+1]=r
            self.groundLevels[#self.groundLevels+1]=r.y
            local base=self.level==1 and self.spawn.y-.13 or -1.02
            local cap=self.level==1 and .05 or .26
            local top=r.y
            if self.level==4 and r.name=="码头" then base,cap,top=-.22,.15,r.y-.10 end
            local surface=(self.level==2 or self.level==7 or self.level==8) and "leafLight" or "cream"
            if self.level==1 then surface="boatDeckIvory" end
            if self.level==4 and r.tier=="high" then surface="leafLight" end
            local pieces={r}
            for _,cut in ipairs(self.map.stairs) do
                if math.min(cut.low,cut.high)<r.y-0.001 then
                    local nextPieces={}
                    for _,p in ipairs(pieces) do
                        local a,b,c,d=math.max(p.x1,cut.x1),math.min(p.x2,cut.x2),math.max(p.z1,cut.z1),math.min(p.z2,cut.z2)
                        if a>=b or c>=d then nextPieces[#nextPieces+1]=p
                        else
                            for _,v in ipairs({{p.x1,a,p.z1,p.z2},{b,p.x2,p.z1,p.z2},{a,b,p.z1,c},{a,b,d,p.z2}}) do
                                if v[2]-v[1]>0.001 and v[4]-v[3]>0.001 then nextPieces[#nextPieces+1]={x1=v[1],x2=v[2],z1=v[3],z2=v[4]} end
                            end
                        end
                    end
                    pieces=nextPieces
                end
            end
            for _,p in ipairs(pieces) do
                self:Mesh(self.root,r.name,"box",Vector3((p.x1+p.x2)/2,(base+top-cap)/2,(p.z1+p.z2)/2),
                    Vector3(p.x2-p.x1,top-base-cap,p.z2-p.z1),self.level==1 and "boatDeckIvory" or "limestone",true)
                self:Mesh(self.root,r.name.."Top","box",Vector3((p.x1+p.x2)/2,top-cap/2,(p.z1+p.z2)/2),
                    Vector3(p.x2-p.x1,cap,p.z2-p.z1),surface)
            end
            if self.level~=1 and self.level~=4 then self.art:TerrainEdge(self.root,r,surface) end
            if self.level~=1 then self.art:ShoreShadow(self.root,r.x1,r.x2,r.z1,r.z2) end
        end
    end
    for _,s in ipairs(self.map.stairs) do
        self.stairs[#self.stairs+1]=s
        s.steps=math.ceil(math.abs(s.high-s.low)/0.28)
        local horizontal=s.direction=="E" or s.direction=="W"
        for i=1,s.steps do
            local t=(i-0.5)/s.steps
            if s.direction=="N" or s.direction=="W" then t=1-t end
            local h=s.low+(s.high-s.low)*i/s.steps
            local x=horizontal and (s.x1+(s.x2-s.x1)*t) or (s.x1+s.x2)/2
            local z=horizontal and (s.z1+s.z2)/2 or (s.z1+(s.z2-s.z1)*t)
            local base=self.level==1 and s.low-.13 or -.60
            self:Mesh(self.root,"Step_"..s.id.."_"..i,"box",Vector3(x,(h+base)/2,z),
                Vector3((s.x2-s.x1)/(horizontal and s.steps or 1),h-base,(s.z2-s.z1)/(horizontal and 1 or s.steps)),
                self.level==1 and "boatDeckIvory" or "cream",true)
            self.groundLevels[#self.groundLevels+1]=h
        end
    end
    table.sort(self.groundLevels,function(a,b) return a>b end)
end
function World:BuildL0()
    self.target=Vector3(-.18,1.60,.14) self.defaultYaw=24 self.pitch=19
    self:SetViewSize(12.2)
    self.bottleCarrier=Group(self.root,"FloatingMilkBottle",Vector3.ZERO)
    self.bottle=Group(self.bottleCarrier,"BottleBoundary",Vector3.ZERO)
    local glassColor=SeaBackdrop.ColorAt(.5,0,.11)
    local rimColor=Color(.76,.93,.85,.58)
    local reflectedColor=Color(1,.93,.75,.88)
    local facetColor=Color(.78,.93,.84,.12)
    local glass=MakeMaterial({glassColor.r,glassColor.g,glassColor.b},glassColor.a)
    local rim=MakeMaterial({rimColor.r,rimColor.g,rimColor.b},rimColor.a)
    local outlineTechnique=cache:GetResource("Technique","Techniques/NoTextureUnlit.xml"):Clone()
    local basePass=outlineTechnique:GetPass("base")
    local outlinePass=outlineTechnique:CreatePass("alpha")
    outlinePass.vertexShader=basePass.vertexShader outlinePass.pixelShader=basePass.pixelShader
    outlinePass.vertexShaderDefines=basePass.vertexShaderDefines outlinePass.pixelShaderDefines=basePass.pixelShaderDefines
    outlinePass.lightingMode=LIGHTING_UNLIT
    outlinePass.blendMode=BLEND_ALPHA outlinePass.depthWrite=false
    outlineTechnique:RemovePass("base")
    rim:SetTechnique(0,outlineTechnique)
    glass:SetTechnique(0,outlineTechnique)
    glass.cullMode=CULL_NONE
    local reflection=MakeMaterial({reflectedColor.r,reflectedColor.g,reflectedColor.b},reflectedColor.a)
    reflection:SetTechnique(0,outlineTechnique)
    local facet=MakeMaterial({facetColor.r,facetColor.g,facetColor.b},facetColor.a)
    facet:SetTechnique(0,outlineTechnique) facet.cullMode=CULL_NONE
    local jadeColor=Color(.24,.64,.56,.46)
    local jade=MakeMaterial({jadeColor.r,jadeColor.g,jadeColor.b},jadeColor.a)
    jade:SetTechnique(0,outlineTechnique) jade.cullMode=CULL_NONE
    self.bottleMaterials={glass,rim,reflection,facet,jade}
    self.bottleColors={glassColor,rimColor,reflectedColor,facetColor,jadeColor}
    self.art:GlassBottle(self.bottle,glass,rim,reflection,facet,jade)
    self.bottleEdges={}
    for _,node in ipairs(self.bottle:GetChildren()) do
        if node.name=="GlassOutline" or node.name=="GlassDepthEdge" then
            self.bottleEdges[#self.bottleEdges+1]={node=node,size=node.scale}
        end
    end
    self.bottleFocus=nil
    -- The water now fills one third of the bottle; keep the mast below its roof.
    self.boat=Group(self.bottleCarrier,"KeepsakeBoat",Vector3(-1.2,BottleWater.LEVEL+.18,0)) self.boat:SetScale(1.32)
    self.art:KeepsakeHull(self.boat,false)
    self.sailFolds={}
    self.art:KeepsakeRig(self.boat,Vector3(.52,.285,0),2.15,1.25,self.sailFolds)
    local person=self:Person(self.boat,"Voyager",Vector3(-.49,.285,.25),"clayLight",true)
    person:SetScale(.58) person.rotation=Quaternion(0,-63,0)
    self.voyagerFace=person:GetChild("TravellerModel"):GetComponent("AnimatedModel")
    if not self.blinkMaterial then
        self.blinkMaterial=self.art.travellerMaterial:Clone()
        self.blinkMaterial:SetTexture(TU_DIFFUSE,cache:GetResource("Texture2D","Textures/VoyagerBlink.png"))
    end
    self.blinkClosed=false
end
function World:BuildBottleWater()
    local surface=self.seaBackdrop.material:Clone()
    surface:SetTechnique(0,self.bottleMaterials[2]:GetTechnique(0))
    surface:SetShaderParameter("MatDiffColor",Variant(Color(1,1,1,.63)))
    self.openSea=SeaBackdrop.OpenWater(self.root,surface)
    self.gulls=SeaBackdrop.MakeGulls(self.root,self.seaBackdrop.material)
    self.bottleWater=BottleWater.New(self)
end
function World:BuildL1()
    self:SetViewSize(10.2) self.target=Vector3(0,1.9,0) self.defaultYaw=236 self.pitch=36
    self.spawn=self:MapPoint("P")
    local hull=Group(self.root,"KeepsakeHull",Vector3.ZERO)
    hull.rotation=Quaternion(0,90,0)
    self.art:KeepsakeHull(hull,true)
    self:MapPlatforms()
    -- The forward steps taper beyond the rectangular main deck. Reuse their
    -- actual meshes for click height, movement bounds and physics.
    for _,node in ipairs(hull:GetChildren(true)) do
        if node.name=="Foredeck" then
            local bounds=node:GetComponent("StaticModel").worldBoundingBox
            self.walkRects[#self.walkRects+1]={x1=bounds.min.x,x2=bounds.max.x,
                z1=bounds.min.z,z2=bounds.max.z,y=bounds.max.y}
            self.groundLevels[#self.groundLevels+1]=bounds.max.y
            SolidBox(node)
        end
    end
    table.sort(self.groundLevels,function(a,b) return a>b end)
    local mast=self.root:CreateChild("ShipMast") mast.position=Vector3(.25,.75,-2.8)
    mast.rotation=Quaternion(0,90,0) self.art:KeepsakeRig(mast,Vector3.ZERO,4.2,2.2)
    PixelMap.Build(self)
end
function World:MapDestinationReady(zoom,clarity) return self.level==1 and PixelMap.Ready(self,zoom,clarity) end
function World:UpdateMapFocus(zoom,clarity) PixelMap.Update(self,zoom,clarity) end
function World:BuildL2()
    self.defaultYaw=30 self.pitch=30 self.target=Vector3(0,1.8,0) self:SetViewSize(13.5)
    self.spawn=self:MapPoint("I") self:MapPlatforms()
    self:Mesh(self.root,"LowStoneShelf","box",Vector3(-.27,-.95,-.3),Vector3(7.9,.48,9.5),"limestoneShade")
    local keyPosition=self:MapPoint("K",.10)+Vector3(0,0,.35)
    local key=Group(self.root,"GrassKey",keyPosition)
    for _,x in ipairs({-.14,.14}) do self:Mesh(key,"KeyBowSide","box",Vector3(x,0,0),Vector3(.075,.08,.30),"gold") end
    for _,z in ipairs({-.12,.12}) do self:Mesh(key,"KeyBowEnd","box",Vector3(0,0,z),Vector3(.28,.08,.075),"gold") end
    self:Mesh(key,"KeyStem","box",Vector3(.40,0,0),Vector3(.55,.08,.10),"gold")
    for _,x in ipairs({.5,.67}) do self:Mesh(key,"KeyTooth","box",Vector3(x,0,-.12),Vector3(.09,.08,.25),"gold") end
    self.objects.key=key
    -- Foreground blades conceal the key; the back remains searchable.
    local patch=self:MapPoint("K")
    for i,v in ipairs({{-.5,-.25,.70},{-.18,-.38,.92},{.16,-.42,.80},{.48,-.28,.65},{.75,-.08,.60},
        {-.65,.1,.55},{-.45,-.6,.45},{.12,-.65,.50},{.55,-.55,.44}}) do
        local p=patch+Vector3(v[1],0,v[2])
        self.art:GrassBlade(self.root,p,.39,v[3]+.13,.26,(i%3-1)*19,"leafMid")
        self.art:GrassBlade(self.root,p+Vector3(-.065,0,.055),.27,v[3]*.77,.20,136+i*13,"leafLight")
    end
    -- A staggered near bank conceals the bow and teeth from the arrival stairs.
    -- The side facing the search path stays open.
    for _,v in ipairs({{.16,-.015,.71,12},{.43,-.10,.81,-19},
        {.73,-.035,.76,6},{.97,.015,.61,-24}}) do
        self.art:GrassBlade(self.root,patch+Vector3(v[1],0,v[2]),.47,v[3],.24,v[4],"leafMid")
    end
    -- Small, uneven groups along the shore and terraces; stairs and approaches stay clear.
    for i,v in ipairs({{-2.4,1.3,1.45},{-2.6,1.3,-.8},{1.7,0,-4.3},
        {-3.7,0,-4.85},{-.9,0,-4.9},{2.6,0,-4.8},{3.3,0,-2.7},{3.45,0,-.9},
        {-3.65,0,-1.1},{-3.1,1.3,.15},{-2.25,1.3,-1.2},{-1.7,1.3,-1.2},
        {2.55,1.3,-.95},{-.5,1.3,1.85},{-2.7,1.3,2.05},
        {-2.6,2.6,2.65},{-1.7,2.6,2.75},{1.6,2.6,2.75},{2.5,2.6,4.65},{-2.3,2.6,4.65}}) do
        local p=Vector3(v[1]+.10,v[2],v[3]+.09)
        self.art:GrassTuft(self.root,p,1,i)
    end
    local g=self:MapPoint("G") local gate=self:Gate(g,0)
    for _,x in ipairs({-2.9,2.9}) do
        self:Mesh(self.root,"FencePost","box",g+Vector3(x,.85,0),Vector3(.32,1.7,.32),"timber")
        for _,y in ipairs({.5,1.15}) do self:Mesh(self.root,"FenceRail","box",g+Vector3(x*.68,y,0),Vector3(1.8,.23,.20),"timber") end
    end
    self.art:OliveTree(self.root,Vector3(-3.05,0,-2.5),1.25,-16)
    -- Two quieter silhouettes frame the path; key/steps retain their existing space.
    self.art:OliveTree(self.root,Vector3(2.49,2.6,4.57),.72,64)
    self.art:OliveTree(self.root,Vector3(-3.55,0,-4.3),.58,-102)
    self:Hotspot("key","草丛里的钥匙",keyPosition,key,.8,self:MapPoint("K")+Vector3(.65,0,.85))
    self:Hotspot("lock","栅栏门锁",self.objects.gateLock.worldPosition,gate,1.6,g+Vector3(1.02,0,-.72))
    self:Hotspot("exit","小镇入口",g+Vector3(0,.8,0),gate,.8,self:MapPoint("E"))
end
function World:BuildL3() Tavern.Build(self) end
function World:WaterTray(x1,x2,z1,z2)
    self:Mesh(self.root,"StoneTrayBase","box",Vector3((x1+x2)/2,-.64,(z1+z2)/2),Vector3(x2-x1,.35,z2-z1),"cream")
    self:Mesh(self.root,"InsetSea","box",Vector3((x1+x2)/2,-.37,(z1+z2)/2),Vector3(x2-x1-.24,.18,z2-z1-.24),"sea")
    for _,x in ipairs({x1+.12,x2-.12}) do self:Mesh(self.root,"TraySide","box",Vector3(x,-.25,(z1+z2)/2),Vector3(.24,.45,z2-z1),"cream") end
    for _,z in ipairs({z1+.12,z2-.12}) do self:Mesh(self.root,"TrayEnd","box",Vector3((x1+x2)/2,-.25,z),Vector3(x2-x1,.45,.24),"cream") end
end
function World:BuildL4()
    self.defaultYaw=30 self.pitch=30 self.target=Vector3(0,1.8,0) self:SetViewSize(14)
    self.spawn=self:MapPoint("I") self:WaterTray(-4.8,4.8,-5.3,5.2) self:MapPlatforms()
    self.art:GrassTuft(self.root,Vector3(-3.09,2.6,3.25),.73,4)
    self.art:GrassTuft(self.root,Vector3(2.04,2.6,3.33),.83,9)
    self.art:GrassTuft(self.root,Vector3(1.60,2.6,3.19),.65,5)
    local booth=Group(self.root,"TicketBooth",Vector3(-1.9,2.6,4))
    self:Mesh(booth,"BoothBack","box",Vector3(0,1.15,.70),Vector3(1.8,2.3,.20),"cream")
    for _,x in ipairs({-.8,.8}) do self:Mesh(booth,"BoothSide","box",Vector3(x,1.15,0),Vector3(.2,2.3,1.5),"cream") end
    self:Mesh(booth,"BoothSill","box",Vector3(0,.45,-.7),Vector3(1.8,.9,.20),"cream")
    self:Mesh(booth,"BoothLintel","box",Vector3(0,2.13,-.7),Vector3(1.8,.34,.20),"cream")
    self.art:Roof(booth,Vector3(0,2.3,0),2.3,2.0,.65)
    -- Keep the existing adult proportions; the taller opening clears the head.
    -- The clerk stands behind the sill, with feet on the same platform as the booth.
    local clerk=TownPeople.Build(self.art,booth,"TicketClerk",Vector3(0,0,-.15),"teal")
    clerk:SetScale(.9)
    self.objects.ticketClerk=clerk
    local plaque=Group(self.root,"DepartureTime",self:MapPoint("T"))
    self:Mesh(plaque,"TimeSign","box",Vector3(0,1.2,0),Vector3(2.5,.9,.16),"paper")
    for _,x in ipairs({-.65,.65}) do self:Mesh(plaque,"SignPost","box",Vector3(x,.5,0),Vector3(.14,1,.14),"leafMid") end
    local icon=Group(plaque,"DepartureBoatIcon",Vector3(-.77,1.2,-.105))
    self:Mesh(icon,"IconHull","box",Vector3(0,-.18,0),Vector3(.59,.085,.025),"teal")
    self:Mesh(icon,"IconKeel","box",Vector3(0,-.25,0),Vector3(.43,.055,.025),"teal")
    self:Mesh(icon,"IconMast","box",Vector3(-.08,.035,0),Vector3(.035,.39,.025),"timber")
    for i=0,3 do
        local width=.29*(4-i)/4
        self:Mesh(icon,"IconSail","box",Vector3(-.045+width/2,-.075+i*.075,0),Vector3(width,.072,.025),"clayLight")
    end
    local segments={{0,.15,.11,.018},{.055,.075,.018,.13},{.055,-.075,.018,.13},{0,-.15,.11,.018},{-.055,-.075,.018,.13},{-.055,.075,.018,.13},{0,0,.11,.018}}
    for i,digit in ipairs({{2,3},{1,6,7,3,4},{1,2,3,4,5,6},{1,2,3,4,5,6}}) do
        local x=({-.50,-.22,.22,.50})[i]+.37
        for _,index in ipairs(digit) do local v=segments[index]
            self:Mesh(plaque,"TimeDigit","box",Vector3(x+v[1]*1.4,1.2+v[2]*1.4,-.09),Vector3(v[3]*1.4,v[4]*1.4,.02),"timber")
        end
    end
    for _,y in ipairs({1.12,1.28}) do self:Mesh(plaque,"Colon","box",Vector3(.37,y,-.09),Vector3(.035,.035,.02),"timber") end
    local clock=Group(self.root,"SquareHarborClock",Vector3(3.1,1.2,1.7))
    self:Mesh(clock,"Plinth","box",Vector3(0,.12,0),Vector3(1.1,.24,.8),"cream")
    self:Mesh(clock,"SlimStem","box",Vector3(0,1.2,.1),Vector3(.35,2.4,.35),"cream")
    self:Mesh(clock,"SquareCase","box",Vector3(0,2.65,0),Vector3(1.55,1.70,.52),"limestone")
    self:Mesh(clock,"IvoryFace","box",Vector3(0,2.65,-.28),Vector3(1.33,1.44,.06),"paper")
    self:Mesh(clock,"TopLip","box",Vector3(0,3.53,0),Vector3(1.65,.16,.60),"cream")
    self:Mesh(clock,"MinuteAtTwelve","box",Vector3(0,2.97,-.33),Vector3(.065,.66,.04),"ink")
    local hour=Group(clock,"PenPivot",Vector3(0,2.65,-.36))
    self:Mesh(hour,"BlackPenHourHand","box",Vector3(0,.25,0),Vector3(.10,.57,.045),"ink")
    self.objects.penClip=self:Mesh(hour,"PenClip","box",Vector3(.08,.16,-.02),Vector3(.04,.22,.05),"gold")
    self.objects.hourHand=hour hour:SetEnabledRecursive(false)
    self:Mesh(clock,"ClockHub","box",Vector3(0,2.65,-.40),Vector3(.12,.12,.06),"ink")
    for _,v in ipairs({{0,.59},{.52,0},{0,-.59},{-.52,0}}) do
        self:Mesh(clock,"HourMark","box",Vector3(v[1],2.65+v[2],-.33),Vector3(.065,.065,.025),"timber")
    end
    local boat=self:Boat(self.root,Vector3(3.4,.03,-4.1)) boat:SetScale(.8)
    self.objects.departureBoat=boat
    -- A real stern opening and one low timber step lead to the empty aft deck.
    -- The old straight route ended inside the mast/sail at the boat's center.
    boat:GetChild("Stern"):SetEnabledRecursive(false)
    for _,z in ipairs({-.49,.49}) do
        self:Mesh(boat,"SternCorner","box",Vector3(-1.3,.39,z),Vector3(.20,.26,.18),"clayLight")
    end
    self.boardingDestination=boat:LocalToWorld(Vector3(-.9,.285,0))
    local deckY=self.boardingDestination.y
    self:Mesh(self.root,"BoardingStep","box",Vector3(2.30,(.09+deckY)/2,-4.1),Vector3(.52,deckY-.09,.64),"timberHoney")
    self.walkRects[#self.walkRects+1]={x1=2.04,x2=2.56,z1=-4.42,z2=-3.78,y=deckY}
    self.walkRects[#self.walkRects+1]={x1=2.432,x2=4.368,z1=-4.26,z2=-3.94,y=deckY}
    self.groundLevels[#self.groundLevels+1]=deckY table.sort(self.groundLevels,function(a,b)return a>b end)
    self.art:WoodPlanks(self.root,Vector3(1.31,.04,-4.2),Vector3(1.62,.10,1))
    for _,x in ipairs({.8,1.9}) do for _,z in ipairs({-4.5,-3.9}) do
        self:Mesh(self.root,"DockLeg","box",Vector3(x,-.3,z),Vector3(.18,.60,.18),"timber")
    end end
    for _,x in ipairs({.65,1.96}) do
        self:Mesh(self.root,"MooringPost","box",Vector3(x,.28,-4.6),Vector3(.21,.56,.21),"timber")
        self:Mesh(self.root,"MooringCap","box",Vector3(x,.52,-4.6),Vector3(.32,.09,.32),"timberHoney")
    end
    self:Hotspot("ticketClerk","售票员",clerk:LocalToWorld(Vector3(0,1.54,-.369)),clerk,.7,Vector3(-1.75,2.6,2.8))
    self:Hotspot("plaque","发船时间",self:MapPoint("T",1.2),plaque,.8,self:MapPoint("T")+Vector3(0,0,-.5))
    self:Hotspot("clock","缺少时针的大钟",Vector3(3.1,3.85,1.35),clock,1,self:MapPoint("A"))
    self:Hotspot("boat","等待出发的船",self:MapPoint("E",.8),boat,.85,self:MapPoint("B"))
    self:Hotspot("exit","登船处",self:MapPoint("E",.8),boat,.85,self:MapPoint("B"))
    -- The sea-facing edge of the plaza is clear of both stair landings.
    self:PlaceFamilyMember("daughter", "daughterHarbor", "小满", Vector3(-1.40,1.2,-1.15), -76, Vector3(0,1.2,-1.40))
end
function World:CastleGarden()
    self:WaterTray(self.level==5 and -5.9 or 1.7,12.3,-7.2,7.1)
    self:MapPlatforms()
    local gate=self:Gate(Vector3(7,2.1,5.6),0)
    self.art:GrassPatch(self.root,Vector3(4.23,.8,-1.63),1.56,1.30,2)
    self.art:GrassPatch(self.root,Vector3(3.89,.8,1.85),1.48,1.56,7)
    self.art:GrassPatch(self.root,Vector3(10.65,.8,1.58),2.12,1.61,3)
    self.art:OliveTree(self.root,Vector3(10.85,.8,1.88),.88,109)
    if self.level==5 then self.art:GrassPatch(self.root,Vector3(-4.93,0,-1.55),.93,.90,11) end
    local water=self:Mesh(self.root,"FishingLake","box",Vector3(7,-.20,-5),Vector3(9.9,.04,4),"sea")
    for _,v in ipairs({{4.0,-5.8,1.1},{8.7,-6.2,1.7},{10,-4.4,.6}}) do
        self:Mesh(self.root,"QuietWaterLine","box",Vector3(v[1],-.175,v[2]),Vector3(v[3],.012,.025),"foam")
    end
    for _,x in ipairs({6.25,7.75}) do self:Mesh(self.root,"FishingPierLeg","box",Vector3(x,-.25,-5.1),Vector3(.25,.5,.25),"cream") end
    self.objects.cat=self:Cat() self.objects.cat.position=Vector3(9,.8,-.4)
    self.objects.guard=TownPeople.Build(self.art,self.root,"SolitaryGatekeeper",Vector3(6.3,2.1,4.4),"leafShade")
    local guard=self.objects.guard
    local staff=Group(guard,"GuardStaff",Vector3(-.49,0,-.11))
    self:Mesh(staff,"Staff","octagon",Vector3(0,.9,0),Vector3(.075,1.8,.075),"timberDark")
    self:Mesh(staff,"StaffSocket","octagon",Vector3(0,1.74,0),Vector3(.13,.11,.13),"timberHoney")
    self:Mesh(staff,"StaffLight","facet",Vector3(0,1.865,0),Vector3(.20,.24,.20),"gold")
    local grip=guard:GetChild("LeftArm"):GetChild("Hand")
    -- A real hip pivot leaves both boots planted; never squash the whole NPC.
    local upperParts=guard:GetChildren()
    local hip=Group(guard,"GuardHip",Vector3(0,.53,0))
    for _,part in ipairs(upperParts) do
        if part.name~="Trouser" and part.name~="Boot" and part~=staff then
            local p=part.position
            part:SetParent(hip) part.position=p-Vector3(0,.53,0)
        end
    end
    local arm=hip:GetChild("RightArm")
    self.guardPose={hip=hip,arm=arm,staff=staff,grip=grip,upperLength=.23,foreLength=.23,contactError=0,
        upper=self:Mesh(arm,"PetUpperSleeve","petUpper",Vector3.ZERO,Vector3(.23,.25,.23),"leafShade"),
        fore=self:Mesh(arm,"PetForeSleeve","petFore",Vector3.ZERO,Vector3(.18,.25,.18),"leafShade"),
        hand=self:Mesh(arm,"PetHand","facet",Vector3.ZERO,Vector3(.18,.12,.105),"tavernPeopleSkin")}
    self:PetCat(0)
    local rod=Group(self.root,"LakeRod",Vector3(7,.16,-4.8))
    self:Beam(rod,"Bamboo",Vector3(-.8,0,0),Vector3(.8,.2,0),.055,"timberDark")
    self:Beam(rod,"Handle",Vector3(-.8,0,0),Vector3(-.4,.05,0),.09,"clayLight")
    self:Beam(rod,"Line",Vector3(.8,.2,0),Vector3(1,-.33,-.55),.015,"paper") self.objects.rod=rod
    -- Feeding consumes the inventory fish; no uneaten model is left on land.
    self.objects.fish=self:CatFish("VoxelFish",Vector3(9,-.172,-5.3),1)
    return gate,rod,water
end
function World:BuildL5()
    self:SetViewSize(17) self.target=Vector3(3.2,2,0) self.spawn=self:MapPoint("I") self:CastleGarden()
    self.pitch=30 self.defaultYaw=30
    self.bridgeNear=Vector3(-2.3,.8,0) self.bridgeFar=Vector3(3.4,.8,-.2)
    self:Hotspot("farBank","对岸庭院",self.bridgeFar,self.objects.gate,.8,self.bridgeFar)
    self:Hotspot("exit","对岸庭院",self.bridgeFar,self.objects.gate,.8,self.bridgeFar)
end
function World:Cat()
    local n,rig=CatRig.New(self.root)
    self.catPose=rig self.catPetAmount=0
    return n
end

function World:CatFish(name,position,scale)
    local fish=Group(self.root,name,position) fish:SetScale(scale)
    -- A quiet silhouette seen through the opaque stylized lake, not a bright
    -- fish sitting on top. The tiny flat profile avoids lighting/shadow bumps.
    local shadow=Material:new()
    shadow:SetTechnique(0,cache:GetResource("Technique","Techniques/NoTextureUnlit.xml"))
    shadow:SetShaderParameter("MatDiffColor",Variant(Color(.31,.53,.49,1)))
    local function shape(part,p,size)
        local node=self:Mesh(fish,part,"facet",p,size,shadow)
        node:GetComponent("StaticModel").castShadows=false
        return node
    end
    shape("FishBody",Vector3(-.05,0,0),Vector3(.79,.006,.36))
    shape("FishTailStem",Vector3(.32,0,0),Vector3(.19,.006,.12))
    for _,side in ipairs({-1,1}) do
        local tail=shape("FishTailFin",Vector3(.49,0,side*.09),Vector3(.30,.006,.16))
        tail.rotation=Quaternion(0,-side*35,0)
    end
    return fish
end
function World:BuildL6()
    self.defaultYaw=30 self.pitch=30 self:SetViewSize(16) self.target=Vector3(7,2.3,0)
    self.spawn=self:MapPoint("I") local gate,rod=self:CastleGarden()
    self:Hotspot("guard","孤独的守卫",self:MapPoint("G",1.4),self.objects.guard,.8,self:MapPoint("G")+Vector3(0,0,-.85))
    self:Hotspot("cat","小猫",self:MapPoint("K",.7),self.objects.cat,.8,self:MapPoint("K")+Vector3(0,0,-.8))
    self:Hotspot("rod","钓竿",self:MapPoint("R",.2),rod,.8,self:MapPoint("R")+Vector3(-.4,0,0))
    self:Hotspot("fishSpot","湖里的鱼影",Vector3(9,-.09,-5.3),self.objects.fish,.8,self:MapPoint("F"))
    self:Hotspot("gate","古堡的门",self:MapPoint("D",1.8),gate,1,self:MapPoint("G"))
    self:Hotspot("exit","门后的路",self:MapPoint("D",1.8),gate,1,self:MapPoint("E"))
end

function World:CatJourney(t)
    local cat=self.objects.cat
    if not cat then return end
    local function smooth(v) v=math.max(0,math.min(1,v)) return v*v*(3-2*v) end
    local seconds=math.max(0,math.min(1,t))*self.catJourneyDuration
    local yaw,walk,distance,eat=0,0,0,0
    self.catPose.climb=-1
    if seconds<1.1 then
        cat.position=Vector3(9,.8,-.4)
        eat=math.sin(seconds/1.1*math.pi)
    elseif seconds<4.7 then
        distance=(seconds-1.1)/3.6*2.6
        if distance<2 then
            cat.position=Vector3(9-distance,.8,-.4)
        else
            cat.position=Vector3(7,.8,-.4+distance-2)
            yaw=90*smooth((distance-2)/.20)
        end
        walk=math.min(1,(seconds-1.1)/.18,(4.7-seconds)/.18)
    elseif seconds<11.7 then
        -- The stair clip plants each paw on the visible five treads. Its Root
        -- carries the rise; a single GroundHeight snap would cut paws through
        -- the risers. Transfer that rise to the actor only when the clip ends.
        self.catPose.climb=(seconds-4.7)/7
        cat.position=Vector3(7,.8,.2+3.6*self.catPose.climb)
        yaw=90
    elseif seconds<12.3 then
        local p=(seconds-11.7)/.6
        cat.position=Vector3(7+.3*p,2.1,3.8+.2*p)
        yaw=90+(146.309932-90)*smooth(p/.3)
        distance=p*math.sqrt(.3*.3+.2*.2)
        walk=math.min(1,p*5,(1-p)*5)
    else
        cat.position=Vector3(7.30,2.1,4.00)
        yaw=146.309932+(32-146.309932)*smooth((seconds-12.3)/1.1)
    end
    cat.rotation=Quaternion(0,yaw,0)
    self:PoseCat(walk,distance/self.catPose.stride*(2*math.pi),smooth((seconds-12.3)/1.1),eat)
    -- Publish the clip time with this actor transform, also when a caller
    -- applies an action frame directly before the drawable worker runs.
    CatRig.Update(self.catPose,self.time,self.seaBackdrop.motion~=false)
    self:PetCat(smooth((seconds-12.6)/1.2))
end

function World:PoseCat(walk,phase,settled,eat)
    if self.catPose then CatRig.Pose(self.catPose,walk,phase,settled,eat) end
end

function World:PetCat(amount)
    local rig=self.guardPose if not rig or not self.catPose then return end
    amount=amount==nil and 1 or amount
    self.catPetAmount=amount
    rig.hip.rotation=Quaternion(-16*amount,0,-8*amount)
    -- The planted staff tilts through the left grip as the torso leans.
    local held=rig.grip:LocalToWorld(Vector3(-.035,0,-.038))
    rig.staff.worldRotation=Quaternion(Vector3.UP,(held-rig.staff.worldPosition):Normalized())
    local stroke=self.seaBackdrop.motion~=false and math.sin(self.time*2.4)*.045*amount or 0
    local head=self.catPose.head
    local anchor=head:GetChild("PetContact")
    local contact=rig.arm:WorldToLocal(anchor:LocalToWorld(Vector3(stroke,0,0)))
    local target=Vector3(0,-.43,-.035):Lerp(contact,amount)
    -- Two rigid segments solve toward the crown of the cat's head. The elbow
    -- bends outwards, keeping the sleeve clear of the torso in side/rear views.
    local upperLength,foreLength=rig.upperLength,rig.foreLength
    local distance=math.max(.05,math.min(upperLength+foreLength-.025,target:Length()))
    local direction=target:Normalized() target=direction*distance
    local elbowGuide=Vector3(.6,1,0)
    local outward=(elbowGuide-direction*elbowGuide:DotProduct(direction)):Normalized()
    local a=(upperLength*upperLength-foreLength*foreLength+distance*distance)/(2*distance)
    local elbow=direction*a+outward*math.sqrt(math.max(0,upperLength*upperLength-a*a))
    ---@param node Node
    ---@param from Vector3
    ---@param to Vector3
    local function segment(node,from,to)
        local d=(to-from) --[[@as Vector3]]
        node.position=(from+to)*.5
        -- Both sleeve lengths are authored once; the solver only rotates them.
        node.rotation=Quaternion(Vector3.UP,d:Normalized())
    end
    segment(rig.upper,Vector3.ZERO,elbow) segment(rig.fore,elbow,target)
    rig.hand.position=target
    rig.contactError=(contact-target):Length()
    -- Align the narrow palm with the head's ear gap, rather than the torso axes.
    rig.hand.worldRotation=rig.arm.worldRotation:Slerp(head.worldRotation,amount)
end

---@param level integer
---@param flags? table<string, boolean>
function World:Load(level, flags)
    self.locomotion=nil
    self.catPose,self.guardPose=nil,nil
    self.unlockTime=nil
    self.obstacles={}
    self.clockView=nil
    assert(level >= 0 and level <= 9, "NearSightWorld: level must be L0..L9")
    self.garden=nil
    -- 清除旧关卡 Lua 引用，再移除其节点树；scene/camera/宽高比保持不变。
    -- 结尾会保留花园节点，海面单独释放，避免与开场海面重叠。
    if self.chapterSea then self.chapterSea.node:Remove() self.chapterSea.node:Dispose() self.chapterSea=nil end
    self.chapterSeaTimer=0.0
    self.player, self.boat, self.bottle, self.bottleWater = nil, nil, nil, nil
    self.bottleCarrier,self.openSea=nil,nil
    self.gulls=nil
    self.voyagerFace,self.sailFolds=nil,nil
    self.objects, self.hotspots, self.walkRects = {}, {}, {}
    self.root:Remove()
    self.root:Dispose()
    self.root = self.scene:CreateChild("NearSight_L" .. level)
    self.level, self.flags = level, {}
    self.map = assert(Maps[level] or Garden.maps[level])
    self.defaultYaw = 150
    self.stairs, self.groundLevels = {}, {0}
    self.time, self.movePulse, self.sailProgress = 0, 0, 0
    self.bottleAlpha, self.hourAngle = 1, 0
    self.target = Vector3(0, 1, 0.3)
    self:SetViewSize(16)
    self.spawn = Vector3(-3, 0, -2)
    self.pitch = 34
    self.zone.fogColor = level == 3 and Color(0.96, 0.90, 0.79) or Color(0.77, 0.83, 0.72)
    self.sun.color = level == 0 and Color(1,.86,.65) or Color(1,.97,.91)
    self.sun.brightness = level == 0 and 1.40 or 1.10
    self.zone.ambientColor = level == 0 and Color(.74,.73,.67) or Color(.70,.72,.70)
    if level == 0 then self:BuildL0()
    elseif level == 1 then self:BuildL1()
    elseif level == 2 then self:BuildL2()
    elseif level == 3 then self:BuildL3()
    elseif level == 4 then self:BuildL4()
    elseif level == 5 then self:BuildL5()
    elseif level == 6 then self:BuildL6()
    else Garden.Build(self,level) end
    if level >= 1 then
        self.player = self:Person(self.root, "NearSightTraveller", self.spawn, "teal", true)
        if level==1 then
            self.player:SetScale(1.4)
            -- Turn with the held paper so it is visible over the near gunwale.
            self.player.rotation=Quaternion(0,55,0)
        end
        self.locomotion=Locomotion.New(self.player)
        if level==1 then self.locomotion:SetHolding(true) end
    end
    Story.Build(self,level)
    self.baseOrthoSize = self.camera.orthoSize
    self:SetYaw(self.defaultYaw)
    if level==0 then self:BuildBottleWater()
    else
        self.chapterSea=SeaBackdrop.OpenWater(self.root,self.seaBackdrop.material,true)
        self.chapterSea.node.position=Vector3(self.target.x,0,self.target.z)
        SeaBackdrop.UpdateOpenWater(self.chapterSea,self.camera,self.seaBackdrop.time,1)
        print("[近视/海面] L"..level.." 已启用开场同款波浪")
    end
    self.mapDetail=nil
    -- 小猫、鱼食等组合效果读取完整 flags，逐项恢复不依赖遍历顺序。
    if flags then
        for id, enabled in pairs(flags) do self:SetFlag(id, enabled == true) end
    end
    if level == 3 then Tavern.Reveal(self, 0, true) end
    if self.garden then Garden.ApplyEasel(self,flags or {}) end
    self:BuildNavigation()
    print(string.format("[NearSightWorld] Loaded L%d: %d hotspots, %d walkable footprints; player=%s",
        level, #self.hotspots, #self.walkRects, tostring(self.player ~= nil)))
end

function World:UpdateAttachments()
    PixelMap.UpdateHeld(self)
    if self.catPose then
        CatRig.UpdateAttachments(self.catPose)
        self:PetCat(self.catPetAmount or 0)
    end
    if self.unlockTime and self.objects.unlockKey and self.locomotion then
        local hand=self.locomotion.model:GetSkeleton():GetBone("R_Hand")
        if hand then
            self.objects.unlockKey.worldPosition=hand:GetFinalWorldTransform():Translation()
            self.objects.unlockKey.worldRotation=Quaternion(0,0,32*math.sin(math.pi*math.min(1,math.max(0,(self.unlockTime-.3)/.4))))
        end
    end
end

function World:BeginUnlock()
    self.unlockTime=0
    self.objects.unlockKey:SetEnabledRecursive(true)
    self.locomotion:Unlock()
end

-- The authored clip reaches this model-space grip; solve the feet from the
-- actual visual transform, so character size and mesh centering stay accounted for.
function World:UnlockStandPoint()
    local hole=self.objects.gateLock:LocalToWorld(Vector3(0,-.015,-.065))
    local grip=self.player:GetChild("TravellerModel"):LocalToWorld(Vector3(.12,.60,.22))
    local offset=grip-self.player.worldPosition+Vector3(0,0,.165)
    local p=hole-offset
    return Vector3(p.x,self:GroundHeight(p.x,p.z),p.z)
end

function World:BuildNavigation()
    self.obstacles={}
    -- Plan view: [rotated NPC mesh bounds] <--- .39m player radius ---> o
    -- Use the same body clearance for walking, pathfinding and save recovery.
    for _,hotspot in ipairs(self.hotspots) do
        if hotspot.obstacleBounds then
            self.obstacles[#self.obstacles+1]={name=hotspot.id,bounds=hotspot.obstacleBounds}
        end
    end
    local solidNames={RootedTrunk=true,TimberPost=true,ThickGatePier=true,BoothBack=true,BoothSide=true,
        BoothSill=true,SlimStem=true,SignPost=true,TableTop=true,BackBar=true,Stool=true,ShoreStone=true,
        WorkSurface=true,SlenderPost=true,SideRail=true,SquareMast=true,MastFoot=true,SailRow=true}
    if self.level==1 then
        solidNames.PortGunwale,solidNames.StarboardGunwale=true,true
        solidNames.SternTransom,solidNames.ForeStem=true,true
    end
    for _,node in ipairs(self.root:GetChildren(true)) do
        if solidNames[node.name] then
            local drawable=node:GetComponent("StaticModel")
            if drawable then self.obstacles[#self.obstacles+1]={name=node.name,bounds=drawable.worldBoundingBox} end
        end
    end
end

function World:HitsObstacle(x,z)
    local y=self:GroundHeight(x,z)
    local radius=.39
    for _,obstacle in ipairs(self.obstacles or {}) do
        local b=obstacle.bounds
        if b.max.y>y+.18 and b.min.y<y+1.72 then
            local dx=math.max(b.min.x-x,0,x-b.max.x)
            local dz=math.max(b.min.z-z,0,z-b.max.z)
            if dx*dx+dz*dz<radius*radius then return true end
        end
    end
    for _,name in ipairs({"guard","cat"}) do
        local node=self.objects[name]
        if node then
            local p=node.worldPosition
            local r=name=="guard" and .64 or .57
            if math.abs(p.y-y)<.4 and (x-p.x)^2+(z-p.z)^2<r*r then return true end
        end
    end
    return false
end

function World:GateHit(ray)
    if self.level~=2 or self.flags.gateOpened then return false end
    local gate=self.objects.gate
    local origin=gate:WorldToLocal(ray.origin)
    local direction=gate:WorldToLocal(ray.origin+ray.direction)-origin
    if math.abs(direction.z)<.00001 then return false end
    local t=-origin.z/direction.z
    local p=origin+direction*t
    return t>0 and math.abs(p.x)<=1.43 and p.y>=0 and p.y<=2.15
end

function World:GateProgress(progress)
    local t=math.max(0,math.min(1,progress))
    self.objects.gatePivot.rotation=Quaternion(0,-98*t*t*(3-2*t),0)
    if self.objects.lockShackle then self.objects.lockShackle.position=Vector3(.045,.12+.07*math.min(1,t*5),0) end
end

---@param size number 正交视野的垂直范围（米）。
function World:SetViewSize(size)
    -- 引擎的标量 orthoSize setter 同时将 aspectRatio 重置为 1。
    -- 切关、缩放、读档和复位必须在同一次调用中恢复当前窗口比例。
    self.camera.orthoSize = size
    self.camera.autoAspectRatio = false
    self.camera.aspectRatio = graphics:GetWidth() / math.max(1, graphics:GetHeight())
    if self.seaBackdrop then self.seaBackdrop:Update(0, self.camera) end
end

---@param yaw number 固定目标的环绕方位；0从-Z观察，180观察物体背面。
function World:SetYaw(yaw)
    self.yaw = yaw % 360
    local radians = math.rad(self.yaw)
    local distance = 18
    local height = distance * math.tan(math.rad(self.pitch))
    -- Keep the diorama to the left of the focus dial without stretching its projection.
    local focus = self.target + Vector3(math.cos(radians),0,math.sin(radians)) * (self.level == 0 and 0 or 2.0)
    self.cameraNode.position = focus + Vector3(math.sin(radians) * distance, height, -math.cos(radians) * distance)
    self.cameraNode:LookAt(focus)
end

function World:GetYaw() return self.yaw end

function World:FocusClock()
    if self.clockView then return end
    self.clockView={yaw=self.yaw,pitch=self.pitch,target=self.target,size=self.camera.orthoSize,t=0}
end
function World:LeaveClock()
    local p=self.clockView if not p then return end
    self.clockView=nil self.pitch=p.pitch self.target=p.target
    self:SetViewSize(p.size) self:SetYaw(p.yaw)
end
function World:UpdateClockFocus(dt)
    local p=self.clockView if not p then return end
    p.t=math.min(1,p.t+dt/.55)
    local t=self.seaBackdrop.motion==false and 1 or p.t*p.t*(3-2*p.t)
    self.pitch=p.pitch*(1-t)
    self.target=p.target:Lerp(Vector3(1.1,3.85,1.4),t)
    self:SetViewSize(p.size+(4.8-p.size)*t)
    local yaw=(p.yaw+180)%360-180 self:SetYaw(yaw*(1-t))
end
function World:GetPitch() return self.pitch end
function World:GetSpawn() return self.spawn end
function World:GetPlayerPosition() return self.player and self.player.worldPosition or self.spawn end

---@param position Vector3 世界坐标下的脚底位置。
function World:SetPlayer(position)
    if self.player then self.player.worldPosition = Vector3(position.x, self:GroundHeight(position.x, position.z), position.z) end
end

-- Scripted walks already own a safe route and its height (including the boat deck).
-- Teleports/save restoration keep using SetPlayer, so they never advance the gait.
---@param position Vector3 世界坐标下沿动作路径插值的脚底位置。
---@return number 本帧实际水平移动距离。
function World:MovePlayerAlongAction(position)
    if not self.player then return 0 end
    local from = self.player.worldPosition
    local delta = Vector3(position.x - from.x, 0, position.z - from.z)
    local distance = delta:Length()
    self.player.worldPosition = position
    if distance > .00001 then
        if self.locomotion then self.locomotion:Moved(distance) end
        self.player.worldRotation = Quaternion(0, math.deg(math.atan(-delta.x, -delta.z)), 0)
        self.movePulse = 0.12
    end
    return distance
end

---@param clarity number
function World:SetBottleFocus(clarity)
    if self.level~=0 or self.bottleFocus==clarity then return end
    self.bottleFocus=clarity
    -- Preserve a continuous silhouette when the whole scene is sampled coarsely.
    local thickness=.06*math.max(1,.45*2^(4*(1-clarity/100)))
    for _,edge in ipairs(self.bottleEdges) do
        local s=edge.size
        edge.node.scale=Vector3(math.max(s.x,thickness),math.max(s.y,thickness),math.max(s.z,thickness))
    end
end
---@param alpha number
function World:SetBottleAlpha(alpha)
    self.bottleAlpha = math.max(0, math.min(1, alpha))
    if not self.bottle then return end
    self.bottle:SetEnabledRecursive(self.bottleAlpha > 0.001)
    for i, mat in ipairs(self.bottleMaterials) do
        local c = assert(self.bottleColors[i])
        mat:SetShaderParameter("MatDiffColor", Variant(Color(c.r, c.g, c.b, c.a * self.bottleAlpha)))
    end
end

---@param t number 开场归一化进度，不是秒数。
function World:Sail(t)
    self.sailProgress = math.max(0, math.min(1, t))
    if self.level == 0 and self.boat then
        local y=self.bottleWater and self.bottleWater:FloatHeight(-1.2+8*self.sailProgress) or BottleWater.LEVEL+.18
        self.boat.position = Vector3(-1.2 + 8 * self.sailProgress, y, 0)
    end
end

---@param degrees number 默认镜头看钟面时顺时针旋转；0为12点，90为3点。
function World:SetHourAngle(degrees)
    self.hourAngle = degrees % 360
    local hour = self.objects.hourHand
    if hour then hour.rotation = Quaternion(0, 0, -self.hourAngle) end
end

---@param id string
---@param enabled boolean
function World:SetFlag(id, enabled)
    local changed = self.flags[id] ~= enabled
    self.flags[id] = enabled
    if id == "mapTaken" and self.objects.map then self.objects.map:SetEnabledRecursive(not enabled) end
    if id == "keyTaken" and self.objects.key then self.objects.key:SetEnabledRecursive(not enabled) end
    if id == "tavernDoorOpen" then
        if self.objects.tavernDoor then self.objects.tavernDoor.rotation = Quaternion(0, enabled and -170 or 0, 0) end
    end
    if id == "penMounted" and self.objects.hourHand then self.objects.hourHand:SetEnabledRecursive(enabled) end
    if id == "departureUnlocked" then
        -- The boat waits visibly at the dock before its departure unlocks.
        if self.objects.departureGlow then self.objects.departureGlow:SetEnabledRecursive(enabled) end
    end
    if id == "gateOpened" and self.objects.gatePivot then
        self:GateProgress(enabled and 1 or 0)
        local barrier = self.objects.gateBarrier
        if barrier then
            barrier:SetEnabledRecursive(not enabled)
            local body = barrier:GetComponent("RigidBody")
            local shape = barrier:GetComponent("CollisionShape")
            if body then body.enabled = not enabled end
            if shape then shape.enabled = not enabled end
        end
    end
    if id == "bridgeCrossed" and enabled and self.level == 5 then self:SetPlayer(self.bridgeFar) end
    if id == "rodOwned" and self.objects.rod then self.objects.rod:SetEnabledRecursive(not enabled) end
    if self.level == 6 then
        local cat = self.objects.cat
        local withGuard = self.flags.catWithGuard == true
        if cat then
            cat.position = withGuard and Vector3(7.30,2.1,4.00) or Vector3(9,.8,-.4)
            cat.rotation=Quaternion(0,withGuard and 32 or 0,0)
            self:PoseCat(0,0,withGuard and 1 or 0,0) self:PetCat(withGuard and 1 or 0)
            self.catPose.climb=-1
            CatRig.Update(self.catPose,self.time,self.seaBackdrop.motion~=false)
            for _, hotspot in ipairs(self.hotspots) do
                if hotspot.id == "cat" then
                    hotspot.position = cat.worldPosition + Vector3(0, 0.3, 0)
                    hotspot.approach = cat.worldPosition + (withGuard and Vector3(.5,0,-.70) or Vector3(0,0,-.8))
                end
            end
        end
        if self.objects.fish then
            self.objects.fish:SetEnabledRecursive(not self.flags.fishObtained and not self.flags.catFed)
        end
        if self.objects.completeFlag then self.objects.completeFlag:SetEnabledRecursive(self.flags.chapterComplete == true) end
    end
    if changed then print("[NearSightWorld] L" .. self.level .. " flag " .. id .. "=" .. tostring(enabled)) end
end

---@param x number
---@param z number
---@return number?
function World:SurfaceHeight(x,z)
    if self.garden then local h=Garden.Surface(self,x,z) if h then return h end end
    local height=nil
    for _,r in ipairs(self.walkRects) do
        if InRect(x,z,r) then height=math.max(height or -100,r.y or 0) end
    end
    for _,r in ipairs(self.stairs) do
        if InRect(x,z,r) then
            local t=(r.direction=="E" or r.direction=="W") and (x-r.x1)/(r.x2-r.x1) or (z-r.z1)/(r.z2-r.z1)
            if r.direction=="N" or r.direction=="W" then t=1-t end
            local i=math.max(1,math.min(r.steps,math.floor(t*r.steps)+1))
            return r.low+(r.high-r.low)*i/r.steps
        end
    end
    return height
end
function World:IsWalkable(x,z)
    if x~=x or z~=z or self:SurfaceHeight(x,z)==nil then return false end
    if self:HitsObstacle(x,z) then return false end
    if self.garden and not Garden.Walkable(self,x,z) then return false end
    if self.level==2 then
        -- Include the traveller's body radius, not just the foot point.
        if not self.flags.gateOpened and z>=3.22 and self:GroundHeight(x,z)>2 then return false end
        if z>=3.22 and z<=4.38 and math.abs(x)>.65 then return false end
        if self.flags.gateOpened then
            local p=self.objects.gatePivot:WorldToLocal(Vector3(x,self:GroundHeight(x,z),z))
            if p.x>-.40 and p.x<2.4 and math.abs(p.z)<.53 then return false end
        end
    elseif self.level==3 then return Tavern.Walkable(self,x,z)
    elseif self.level==5 or self.level==6 then
        if not self.flags.gateOpened and x>=2 and z>=5.05 then return false end
        if z>=5.05 and z<=6.2 and (x<5.9 or x>8.1) then return false end
    end
    return true
end
function World:GroundHeight(x,z) return self:SurfaceHeight(x,z) or 0 end

function World:CanStep(x1, z1, x2, z2)
    local dx, dz = x2 - x1, z2 - z1
    local samples = math.max(1, math.ceil(math.sqrt(dx * dx + dz * dz) / 0.035))
    local previousHeight = self:GroundHeight(x1, z1)
    for i = 1, samples do
        local x, z = x1 + dx * i / samples, z1 + dz * i / samples
        local height = self:GroundHeight(x, z)
        if not self:IsWalkable(x, z) or math.abs(height - previousHeight) > 0.30 then return false end
        previousHeight = height
    end
    return true
end

function World:IsInsideTavern()
    local p = self:GetPlayerPosition()
    return self.level == 3 and self.flags.tavernDoorOpen == true and Tavern.ContainsInterior(p.x, p.z)
end

function World:SyncTavernReveal(immediate)
    if self.level == 3 then Tavern.Reveal(self, 0, immediate) end
end

-- 射线逐层求交；只接受实际表面高度，避免点击高台落到背后的 y=0 平面。
---@param ray Ray
---@return Vector3?
function World:GroundPoint(ray)
    if math.abs(ray.direction.y) < 0.001 then return nil end
    for _,height in ipairs(self.groundLevels) do
        local d=(height-ray.origin.y)/ray.direction.y
        if d>0 then
            local p=ray.origin+ray.direction*d
            if self:IsWalkable(p.x,p.z) and math.abs(self:GroundHeight(p.x,p.z)-height)<0.01 then return p end
        end
    end
    return nil
end

---@param target Vector3
---@param dt number
---@return boolean 是否到达；false也可能表示路径碰到海面或关闭的门。
function World:MovePlayer(target, dt)
    if not self.player then return false end
    local from = self.player.worldPosition
    local delta = Vector3(target.x - from.x, 0, target.z - from.z)
    local distance = delta:Length()
    if distance <= 0.025 then return true end
    local step = math.min(distance, self.playerSpeed * math.max(0, dt))
    if step <= 0 then return false end
    local direction = delta / distance
    local nextPosition = from + direction * step
    if not self:CanStep(from.x, from.z, nextPosition.x, nextPosition.z) then return false end
    self.player.worldPosition = Vector3(nextPosition.x, self:GroundHeight(nextPosition.x, nextPosition.z), nextPosition.z)
    if self.locomotion then self.locomotion:Moved(step) end
    -- 小人正脸朝局部 -Z，将其朝向与本次平面移动方向对齐。
    self.player.rotation = Quaternion(0, math.deg(math.atan(-direction.x, -direction.z)), 0)
    self.movePulse = 0.12
    return distance - step <= 0.025
end

---@param dt number
function World:Update(dt)
    if self.locomotion then self.locomotion:Update(dt) end
    if self.unlockTime then
        self.unlockTime=self.unlockTime+dt
        if self.unlockTime>=.85 then self.objects.unlockKey:SetEnabledRecursive(false) self.unlockTime=nil end
    end
    self:UpdateClockFocus(dt)
    self.seaBackdrop:Update(dt, self.camera)
    if self.chapterSea then
        self.chapterSeaTimer=self.chapterSeaTimer+dt
        if self.chapterSeaTimer>=1/18 then
            self.chapterSeaTimer=0
            SeaBackdrop.UpdateOpenWater(self.chapterSea,self.camera,self.seaBackdrop.time,1)
        end
    end
    if self.bottleWater then
        self.bottleWater:Update(dt)
        local t=self.bottleWater.time
        SeaBackdrop.FlyGulls(self.gulls,self.camera,self.cameraNode,t,self.seaBackdrop.motion and not self.storyEnding and self.sailProgress==0)
        for i,hinge in ipairs(self.sailFolds) do
            hinge.rotation=Quaternion(0,(1.5+.65*i)*math.sin(2.2*t-.47*i)+1.2*math.sin(3.1*t-.75*i),0)
        end
        if not self.storyEnding then
            local phase=self.time%8.3
            local closed=(phase>1.75 and phase<1.93) or (phase>6.25 and phase<6.42)
            if self.blinkClosed~=closed then
                self.voyagerFace.material=closed and self.blinkMaterial or self.art.travellerMaterial
                self.blinkClosed=closed
            end
        end
    end
    if self.level == 3 then Tavern.Reveal(self, dt, false) end
    self.time = self.time + math.max(0, dt)
    if self.catPose and self.flags.catWithGuard then self.catPose.climb=-1 self:PoseCat(0,0,1,0) self:PetCat() end
    if self.catPose then CatRig.Update(self.catPose,self.time,self.seaBackdrop.motion~=false) end
    self.movePulse = math.max(0, self.movePulse - math.max(0, dt))
    -- 航行横向位置由 Sail(t) 控制，瓶内水只附加轻微起伏；机关状态保持 main 权威。
    -- 不逐帧遍历场景、创建资源或输出日志。
end

return World
