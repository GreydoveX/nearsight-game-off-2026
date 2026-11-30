-- Camera-facing ocean backdrop: a smooth vertex-color gradient and five sparse ripple pairs.
-- Lives behind the 3D world and is sampled with the world; no overlay can obscure the island.
---@class NearSightSea
---@field node Node
---@field material Material
---@field rippleRoot Node
---@field time number
---@field motion boolean
local Sea = {}
Sea.__index = Sea
-- Shared by the backdrop, bottle and its water: screen Y, not world height.
function Sea.ColorAt(screenY,shade,alpha)
    local t=math.max(0,math.min(1,screenY))
    shade=shade or 0
    return Color(.33+.37*t+shade,.65+.23*t+shade,.69+.14*t+shade,alpha or 1)
end
---@param cameraNode Node
---@return NearSightSea
function Sea.New(cameraNode)
    local self = setmetatable({}, Sea)
    self:init(cameraNode)
    return self
end
function Sea:init(cameraNode)
    self.node = cameraNode:CreateChild("QuietLagoonBackdrop")
    self.node.position = Vector3(0, 0, 95)
    self.material = Material:new()
    self.material:SetTechnique(0, cache:GetResource("Technique", "Techniques/NoTextureUnlit.xml"))
    self.material.vertexShaderDefines = "VERTEXCOLOR"
    self.material.pixelShaderDefines = "VERTEXCOLOR NOFOG"
    self.material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    self.material.cullMode = CULL_NONE
    local mesh = self.node:CreateComponent("CustomGeometry")
    mesh:BeginGeometry(0, TRIANGLE_LIST)
    for _, p in ipairs({{-0.5,-0.5},{-0.5,0.5},{0.5,0.5},{-0.5,-0.5},{0.5,0.5},{0.5,-0.5}}) do
        mesh:DefineVertex(Vector3(p[1], p[2], 0))
        mesh:DefineNormal(Vector3(0, 0, -1))
        mesh:DefineColor(Sea.ColorAt(p[2]>0 and 0 or 1))
    end
    mesh:Commit()
    mesh:SetMaterial(self.material)
    mesh.castShadows = false
    self.rippleRoot = self.node:CreateChild("SparseWaterRipples")
    local ripples = self.rippleRoot:CreateComponent("CustomGeometry")
    ripples:BeginGeometry(0, TRIANGLE_LIST)
    for _, p in ipairs({{-0.35,0.25},{0.21,0.36},{-0.35,-0.30},{0.28,-0.20},{0.38,0.08}}) do
        for row = 0, 1 do
            local x, y = p[1] + row * 0.016, p[2] - row * 0.012
            local w, h = 0.026 - row * 0.006, 0.0012
            for _, v in ipairs({{-w,0},{0,h},{w,0},{-w,0},{w,0},{0,-h}}) do
                ripples:DefineVertex(Vector3(x + v[1], y + v[2], -0.0001))
                ripples:DefineNormal(Vector3(0, 0, -1))
                ripples:DefineColor(Color(0.70,0.87,0.84))
            end
        end
    end
    ripples:Commit()
    ripples:SetMaterial(self.material)
    ripples.castShadows = false
    self.time, self.motion = 0, true
end
function Sea:Update(dt, camera)
    self.node.scale = Vector3(camera.orthoSize * camera.aspectRatio * 1.01, camera.orthoSize * 1.01, 1)
    if self.motion then self.time = self.time + dt end
    self.rippleRoot.position = Vector3(math.sin(self.time * 0.16) * 0.002, 0, 0)
end

-- Model faces point left; the wings sweep back along the body toward the tail.
function Sea.MakeGulls(root,material)
    local flock={node=root:CreateChild("PassingGulls"),birds={}}
    local ivory=Color(.96,.94,.83)
    local grey=Color(.73,.80,.79)
    local dark=Color(.34,.43,.46)
    local function mesh(node)
        local g=node:CreateComponent("CustomGeometry")
        g:BeginGeometry(0,TRIANGLE_LIST)
        return g
    end
    local function tri(g,a,b,c,color)
        for _,p in ipairs({a,b,c}) do
            g:DefineVertex(p) g:DefineNormal(Vector3.UP) g:DefineColor(color)
        end
    end
    local function finish(g)
        g:Commit() g:SetMaterial(material) g.castShadows=false
    end
    for i=1,3 do
        local bird=flock.node:CreateChild("SeaGull")
        local body=mesh(bird)
        local head,back,belly=Vector3(-.30,.055,0),Vector3(.26,.018,0),Vector3(-.08,-.063,0)
        local wings={}
        for _,side in ipairs({-1,1}) do
            local flank=Vector3(-.11,.03,side*.072)
            tri(body,head,back,flank,ivory) tri(body,head,flank,belly,grey)
            tri(body,flank,back,belly,grey)
            tri(body,back,Vector3(.41,.046,side*.105),flank,ivory)
            tri(body,head,Vector3(-.39,.033,0),Vector3(-.27,.014,side*.036),Color(.88,.69,.40))
            local wing=bird:CreateChild("Wing")
            wings[#wings+1]=wing
            wing.position=Vector3(-.06,.027,side*.045)
            local g=mesh(wing)
            local a,b=Vector3.ZERO,Vector3(.18,0,0)
            local elbow=Vector3(-.04,.07,side*.35)
            local wrist=Vector3(.13,.055,side*.49)
            local tip=Vector3(.28,.0,side*.72)
            tri(g,a,b,elbow,ivory) tri(g,b,wrist,elbow,grey)
            tri(g,elbow,wrist,Vector3(.14,.05,side*.57),ivory)
            tri(g,wrist,Vector3(.14,.05,side*.57),tip,dark)
            finish(g)
        end
        finish(body)
        flock.birds[i]={node=bird,wings=wings}
    end
    flock.node:SetEnabled(false)
    return flock
end

function Sea.FlyGulls(flock,camera,eye,time,visible)
    local t=time%22
    flock.node:SetEnabled(visible and t<11)
    if not visible or t>=11 then return end
    local size=camera.orthoSize
    for i,b in ipairs(flock.birds) do
        local phase=t-(i-1)*.64
        local x=1.05-.090*phase
        local y=.16+.025*(i%2)-.0028*phase*phase+.007*math.sin(phase*1.5+i)
        b.node.worldPosition=eye:LocalToWorld(Vector3((x-.5)*size*camera.aspectRatio,(.5-y)*size,22+i*.25))
        b.node.worldRotation=eye.worldRotation*Quaternion(24,-36,3+3*math.sin(phase*.94+i))
        b.node:SetScale(size*(.076-.006*i))
        local beat=math.max(0,math.sin(phase*1.45+i*.9))*math.sin(phase*8.5+i)
        for j,wing in ipairs(b.wings) do
            wing.rotation=Quaternion((j==1 and 1 or -1)*(9+24*beat),0,0)
        end
    end
end

-- 封面瓶中海保留更明显的开场起伏；关卡外围海面使用更柔和的版本。
function Sea.CoverSwell(x,z,time)
    return .14*math.sin(.43*x+.58*z-1.32*time)+.045*math.sin(.68*z-.26*x-.81*time)
end
function Sea.Swell(x,z,time)
    return .055*math.sin(.43*x+.58*z-.62*time)+.018*math.sin(.68*z-.26*x-.38*time)
end

function Sea.OpenWater(root,material,wide)
    local node=root:CreateChild(wide and "ChapterSeaSurface" or "OpeningSeaSurface")
    local mesh=node:CreateComponent("CustomGeometry")
    mesh:SetDynamic(true) mesh:BeginGeometry(0,TRIANGLE_LIST)
    local points,indices={},{}
    local nx,nz=wide and 48 or 32,wide and 48 or 20
    local waterY=wide and -.82 or -.23
    for z=0,nz do
        for x=0,nx do
            local px,pz=(x-nx/2)*(wide and 1.6 or .90),(z-nz/2)*(wide and 1.6 or .92)
            points[#points+1]={x=px,z=pz,edge=math.min(1,x/3,z/3,(nx-x)/3,(nz-z)/3)}
        end
    end
    for z=0,nz-1 do
        for x=0,nx-1 do
            local a=z*(nx+1)+x+1
            for _,idx in ipairs({a,a+nx+1,a+1,a+1,a+nx+1,a+nx+2}) do
                indices[#indices+1]=idx
                local p=points[idx]
                mesh:DefineVertex(Vector3(p.x,waterY,p.z))
                mesh:DefineNormal(Vector3.UP) mesh:DefineColor(Color.WHITE)
            end
        end
    end
    -- Broken curved crests beside the partially submerged bottle.
    local waves={{-3.8,-2.72,1.35},{1.5,-2.65,1.15},{-6.6,.45,.78},{3.0,2.57,.87},{-.55,-4.15,1.05}}
    if wide then
        -- 各关卡外围铺开同样的弧形浪线，避免海面只在原点附近有细节。
        waves={}
        for row=-3,3 do for col=-3,3 do
            waves[#waves+1]={col*8+(row%2)*3,row*7,1.05+(col%3)*.18}
        end end
    end
    for _,wave in ipairs(waves) do
        local first=#points+1
        for j=0,8 do
            local t=j/8
            local x=wave[1]+wave[3]*(t*2-1)
            local z=wave[2]-.21*math.sin(t*math.pi)
            for side=0,1 do
                points[#points+1]={x=x,z=z+side*.055*math.sin(t*math.pi),edge=1,wake=true}
            end
        end
        for j=0,7 do
            local a=first+j*2
            for _,idx in ipairs({a,a+1,a+2,a+2,a+1,a+3}) do
                indices[#indices+1]=idx
                local p=points[idx]
                mesh:DefineVertex(Vector3(p.x,waterY+.018,p.z))
                mesh:DefineNormal(Vector3.UP) mesh:DefineColor(Color.WHITE)
            end
        end
    end
    mesh:Commit() mesh:SetMaterial(material) mesh.castShadows=false
    return {node=node,mesh=mesh,points=points,indices=indices,waterY=waterY,cover=not wide}
end

function Sea.UpdateOpenWater(surface,camera,time,strength)
    surface.node:SetEnabled(strength>.001)
    if strength<=.001 then return end
    for _,p in ipairs(surface.points) do
        local x=p.x+(p.wake and .24*math.sin(time*1.32+p.z) or 0)
        local origin=surface.node.worldPosition
        local swell=surface.cover and Sea.CoverSwell or Sea.Swell
        local h=swell(x+origin.x,p.z+origin.z,time)
        local pos=Vector3(x,surface.waterY+h+(p.wake and .018 or 0),p.z)
        local tint=p.edge*strength
        local crest=math.max(0,(h-.055)/.13)
        local c=Sea.ColorAt(camera:WorldToScreenPoint(surface.node:LocalToWorld(pos)).y)
        local shade=(.24*h+.080*crest*crest)*tint
        if p.wake then shade=shade+(.10+.06*math.sin(time*1.32+p.z))*tint end
        c.r=c.r+shade*1.4 c.g=c.g+shade c.b=c.b+shade*.78
        p.position,p.color=pos,c:ToUInt()
    end
    for i,idx in ipairs(surface.indices) do
        local p=surface.points[idx]
        local v=surface.mesh:GetVertex(0,i-1)
        v.position=p.position v.color=p.color
    end
    surface.mesh:Commit()
end
return Sea
