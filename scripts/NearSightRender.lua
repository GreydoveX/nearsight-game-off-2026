-- 世界以独立低分辨率纹理绘制；界面仍由 Yoga 按设备逻辑分辨率渲染。
local UI = require("urhox-libs/UI")
local Render = {}
Render.__index = Render

---@param scene Scene
---@param camera Camera
---@param clarity? number
function Render.New(scene, camera, clarity)
    local self = setmetatable({}, Render)
    self:init(scene, camera, clarity)
    return self
end

---@param scene Scene
---@param camera Camera
---@param clarity? number
function Render:init(scene, camera, clarity)
    self.scene = scene
    self.camera = camera
    self.texture = Texture2D:new()
    self.texture:SetNumLevels(1)
    self.viewport = Viewport:new(scene, camera)
    self.viewport:SetRenderPath(cache:GetResource("XMLFile", "RenderPaths/Forward.xml"))
    -- 单独放大到屏幕分辨率，避免 UI 图片桥接的双线性采样把色块重新抹糊。
    self.presentationScene = Scene()
    self.presentationScene:CreateComponent("Octree")
    local cameraNode = self.presentationScene:CreateChild("PixelPresentationCamera")
    cameraNode.position = Vector3(0, 0, -2)
    local presentationCamera = cameraNode:CreateComponent("Camera")
    presentationCamera.orthographic = true
    presentationCamera.orthoSize = 2
    presentationCamera.autoAspectRatio = false
    presentationCamera.aspectRatio = 1
    self.presentationCamera = presentationCamera
    local quad = self.presentationScene:CreateChild("NearestNeighbourQuad"):CreateComponent("CustomGeometry")
    quad:BeginGeometry(0, TRIANGLE_LIST)
    local vertices = {
        {-1, -1, 0, 1}, {-1, 1, 0, 0}, {1, 1, 1, 0},
        {-1, -1, 0, 1}, {1, 1, 1, 0}, {1, -1, 1, 1},
    }
    for _, v in ipairs(vertices) do
        quad:DefineVertex(Vector3(v[1], v[2], 0))
        quad:DefineNormal(Vector3(0, 0, -1))
        quad:DefineTexCoord(Vector2(v[3], v[4]))
    end
    quad:Commit()
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlit.xml"))
    material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    material:SetTexture(TU_DIFFUSE, self.texture)
    material.cullMode = CULL_NONE
    quad:SetMaterial(material)
    self.presentationViewport = Viewport:new(self.presentationScene, presentationCamera)
    local presentPath = self.presentationViewport:GetRenderPath():Clone()
    while presentPath:GetNumCommands() > 0 do presentPath:RemoveCommand(0) end
    local clear = RenderPathCommand()
    clear.type = CMD_CLEAR
    clear.clearFlags = CLEAR_COLOR | CLEAR_DEPTH | CLEAR_STENCIL
    clear.clearColor = Color(0, 0, 0, 1)
    clear.clearDepth = 1
    clear.useFogColor = false
    presentPath:AddCommand(clear)
    local draw = RenderPathCommand()
    draw.type, draw.pass = CMD_SCENEPASS, "base"
    draw:SetOutputName(0, "viewport")
    presentPath:AddCommand(draw)
    self.presentationViewport:SetRenderPath(presentPath)
    self.clarity = clarity or 100
    self.width = 0
    self.height = 0
    self.disposed = false
    self.resizeTimer = 0
    -- 直接把最近邻放大画面绘制到窗口，再叠加清晰 UI。
    -- 不依赖第二张离屏纹理的自动更新，首次即以低清晰度启动也能显示。
    renderer:SetNumViewports(1)
    renderer:SetViewport(0, self.presentationViewport)
    self:Resize()
end

function Render:Resize()
    if self.disposed then return end
    local w, h = graphics:GetWidth(), graphics:GetHeight()
    if w < 1 or h < 1 then return end
    local sharp = self.clarity >= 99.9
    local budget = sharp and 1 or math.min(1, 1920 / w, 1080 / h)
    local samples = sharp and 4 or 1
    local factor = 2 ^ (4 * (1 - self.clarity / 100))
    local rw = math.max(1, math.ceil(w * budget / factor))
    local rh = math.max(1, math.ceil(h * budget / factor))
    self.physicalWidth, self.physicalHeight = w, h
    -- 即使低清纹理取整后的尺寸未变，窗口比例也可能已经变化。
    self.camera.autoAspectRatio = false
    self.camera.aspectRatio = w / h
    if rw == self.width and rh == self.height and samples == self.samples then return end
    if self.surface then self.surface:SetNumViewports(0) end
    -- Resolve 4x MSAA before presentation; low-vision bands keep their deliberate pixel cells.
    assert(self.texture:SetSize(rw, rh, Graphics:GetRGBAFormat(), TEXTURE_RENDERTARGET, samples, true),
        "世界渲染纹理创建失败")
    self.texture:SetFilterMode(FILTER_NEAREST)
    self.surface = self.texture:GetRenderSurface()
    self.surface:SetViewport(0, self.viewport)
    self.surface:SetUpdateMode(SURFACE_UPDATEALWAYS)
    self.width, self.height, self.samples = rw, rh, samples
end

function Render:SetClarity(value)
    self.clarity = math.max(0, math.min(100, value))
    -- 拖动期间限制纹理重建频率，松手吸附后仍会精确使用对应倍率。
end

function Render:Update(dt)
    self.resizeTimer = self.resizeTimer + dt
    if self.resizeTimer >= 0.05 then
        self.resizeTimer = 0
        self:Resize()
    end
end

function Render:CreateWidget()
    return UI.Widget {
        position = "absolute", top = 0, left = 0,
        width = "100%", height = "100%", pointerEvents = "none",
    }
end

function Render:Dispose()
    self.disposed = true
    renderer:SetNumViewports(0)
    if self.surface then self.surface:SetNumViewports(0) end
    self.presentationScene:Dispose()
    self.texture:Dispose()
end

return Render
