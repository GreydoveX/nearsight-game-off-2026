-- The final flowers remain flowers until this explicitly authored closing film.
-- Keep the actual garden alive while its frame, water and opening boat overlap.
local Sea=require("NearSightSea")
local BottleWater=require("NearSightBottleWater")
local Ending={}
local function ease(t) t=math.max(0,math.min(1,t)) return t*t*(3-2*t) end
local function stage(t,a,b) return ease((t-a)/(b-a)) end
local function within(node,parent)
    while node do if node==parent then return true end node=node.parent end
    return false
end
-- Express every bar as width/length/width around local Y before interpolating.
-- Interpolating an X-long box into a Y-long box directly creates a broad plate.
---@param node Node
---@return Quaternion rotation
---@return Vector3 size
local function beamPose(node)
    local s=node.scale
    local axis,length,width=Vector3.UP,s.y,math.max(s.x,s.z)
    if s.x>s.y and s.x>=s.z then
        axis,length,width=Vector3.RIGHT,s.x,math.max(s.y,s.z)
    elseif s.z>s.y and s.z>s.x then
        axis,length,width=Vector3.FORWARD,s.z,math.max(s.x,s.y)
    end
    local direction=node.worldRotation*axis
    return Quaternion(Vector3.UP,direction),Vector3(width,length,width)
end
local function alphaMaterial(source)
    local m=source:Clone()
    -- Official PBR transparency uses litalpha, not an added alpha pass beside
    -- the opaque litbase/light/depth passes. Cloning retains all textures and
    -- material defines (including vertex color); only the technique changes.
    local path="Techniques/PBR/PBRNoTextureAlpha.xml"
    if source:GetTexture(TU_DIFFUSE) then
        path=source:GetTexture(TU_NORMAL) and "Techniques/PBR/PBRDiffNormalAlpha.xml" or "Techniques/PBR/PBRDiffAlpha.xml"
    end
    m:SetTechnique(0,cache:GetResource("Technique",path))
    return m,source:GetShaderParameter("MatDiffColor"):GetColor()
end
local function fades(root,frame,flowers)
    local out={frame={},flowers={},shore={},bindings={}} local caches={frame={},flowers={},shore={}}
    for _,node in ipairs(root:GetChildren(true)) do
        local model=node:GetComponent("StaticModel") or node:GetComponent("AnimatedModel")
        if model then
            local kind=frame and within(node,frame) and "frame" or flowers and within(node,flowers) and "flowers" or "shore"
            for index=0,model.numGeometries-1 do
                local old=model:GetMaterial(index)
                if old then
                    out.bindings[#out.bindings+1]={model=model,index=index,material=old,castShadows=model.castShadows}
                    local item=caches[kind][old]
                    if not item then
                        local mat,color=alphaMaterial(old) item={material=mat,color=color}
                        caches[kind][old]=item out[kind][#out[kind]+1]=item
                    end
                    model:SetMaterial(index,item.material)
                end
            end
            model.castShadows=false
        end
    end
    return out
end
local function restoreMaterials(fade)
    for _,binding in ipairs(fade.bindings) do
        binding.model:SetMaterial(binding.index,binding.material)
        binding.model.castShadows=binding.castShadows
    end
end
local function tint(items,alpha,seaMix)
    for _,item in ipairs(items) do
        local color=item.color
        if seaMix then color=color:Lerp(Sea.ColorAt(.5,.04),seaMix) end
        item.material:SetShaderParameter("MatDiffColor",Variant(Color(color.r,color.g,color.b,item.color.a*alpha)))
    end
end
function Ending.Clear(w)
    local e=w.storyEnding
    if not e then return end
    w.storyEnding=nil
    if e.oldRoot then e.oldRoot:Remove() e.oldRoot:Dispose() end
    if e.tide then e.tide:Remove() e.tide:Dispose() end
end
function Ending.Begin(w,clarity)
    Ending.Clear(w)
    local oldRoot=w.root local garden=w.garden
    local frame=oldRoot:GetChild("GreenhouseFrame")
    local yaw=w:GetYaw() local radians=math.rad(yaw)
    local fromFocus=w.target+Vector3(math.cos(radians),0,math.sin(radians))*2
    local fromPitch,fromSize=w.pitch,w.camera.orthoSize
    local beams={}
    if frame then
        for _,n in ipairs(frame:GetChildren(true)) do
            if n:GetComponent("StaticModel") and not within(n,garden.glass) then
                local rotation,size=beamPose(n)
                beams[#beams+1]={node=n,position=n.worldPosition,rotation=rotation,size=size}
            end
        end
    end
    local oldFades=fades(oldRoot,frame,garden and garden.flowerRoot)
    -- World.Load may dispose only the temporary placeholder, never this garden.
    w.root=w.scene:CreateChild("EndingLoadPlaceholder")
    w:Load(0,{})
    w.bottleCarrier.position=Vector3.ZERO
    w.bottleCarrier.rotation=Quaternion.IDENTITY
    w.openSea.node:SetEnabled(false)
    local e={oldRoot=oldRoot,oldFades=oldFades,beams=beams,time=0,progress=0,
        -- Reduced motion stops the sea/bobbing through the shared preference;
        -- camera travel keeps its original pace instead of accelerating it.
        duration=8,
        fromFocus=fromFocus,toFocus=w.target,fromYaw=yaw,toYaw=w.defaultYaw,
        fromPitch=fromPitch,toPitch=w.pitch,fromSize=fromSize,toSize=w.camera.orthoSize,
        startClarity=clarity,visualClarity=clarity,boatPosition=w.boat.position,boatScale=w.boat.scale,
        incoming=fades(w.boat),phase=1,tideFront=-5.8}
    for i,b in ipairs(beams) do
        local target=w.bottleEdges[math.floor((i-1)*#w.bottleEdges/#beams)+1].node
        b.toPosition=target.worldPosition
        b.toRotation,b.toSize=beamPose(target)
    end
    w.storyEnding=e
    w:SetBottleAlpha(0) w.boat:SetEnabledRecursive(false) w.bottleWater.node:SetEnabledRecursive(false)
    tint(e.incoming.shore,0)
    e.tide=w.scene:CreateChild("EndingIncomingSea")
    e.tideMesh=e.tide:CreateComponent("CustomGeometry") e.tideMesh:SetDynamic(true)
    e.tideMesh:BeginGeometry(0,TRIANGLE_LIST)
    -- 动态浪面网格 + 前锋白沫线 + 跳跃泡沫块，顶点数固定以便逐帧重写。
    e.tideRows,e.tideCols,e.tideFoam=10,12,20
    for _=1,e.tideRows*e.tideCols*6+e.tideFoam*6 do
        e.tideMesh:DefineVertex(Vector3.ZERO) e.tideMesh:DefineNormal(Vector3.UP)
        e.tideMesh:DefineColor(Sea.ColorAt(.5))
    end
    e.tideMesh:Commit() e.tideMesh:SetMaterial(w.seaBackdrop.material) e.tideMesh.castShadows=false
    e.tide:SetEnabledRecursive(false)
    w.target=fromFocus w.pitch=fromPitch w:SetViewSize(fromSize) w:SetYaw(yaw)
end
function Ending.Update(w,dt)
    local e=w.storyEnding if not e then return false end
    e.time=math.min(e.duration,e.time+math.max(0,dt))
    local p=e.time/e.duration e.progress=p
    local camera=stage(p,.10,.88)
    w.target=e.fromFocus:Lerp(e.toFocus,camera) w.pitch=e.fromPitch+(e.toPitch-e.fromPitch)*camera
    w:SetViewSize(e.fromSize+(e.toSize-e.fromSize)*camera)
    local turn=(e.toYaw-e.fromYaw+180)%360-180 w:SetYaw(e.fromYaw+turn*camera)
    e.visualClarity=e.startClarity+(75-e.startClarity)*stage(p,.28,.90)
    local morph=stage(p,.16,.66)
    local sinking=stage(p,.38,.82)
    e.oldRoot.position=Vector3(0,-5.5*sinking,0)
    for _,b in ipairs(e.beams) do
        b.node.worldPosition=b.position:Lerp(b.toPosition,morph)
        b.node.worldRotation=b.rotation:Slerp(b.toRotation,morph)
        b.node.scale=b.size:Lerp(b.toSize,morph)
    end
    tint(e.oldFades.frame,1-stage(p,.52,.78),morph)
    tint(e.oldFades.flowers,1-stage(p,.40,.67))
    tint(e.oldFades.shore,1-stage(p,.48,.78))
    if p>=.80 and not e.oldHidden then
        e.oldRoot:SetEnabledRecursive(false) e.oldHidden=true
    end
    w:SetBottleAlpha(stage(p,.40,.76))
    local arriving=stage(p,.41,.71)
    w.boat:SetEnabledRecursive(arriving>.001)
    if not e.incomingRestored then
        tint(e.incoming.shore,arriving)
        if p>=.80 then restoreMaterials(e.incoming) e.incomingRestored=true end
    end
    w.boat.position=Vector3(0,.95,1.45):Lerp(e.boatPosition,stage(p,.40,.80))
    w.boat.scale=e.boatScale*(.92+.08*arriving)
    -- 洪峰分两波涌来：主浪推进、后浪补满；浪面随海浪起伏，前锋抬起浪头拍出白沫。
    local wave1=stage(p,.29,.56)
    local wave2=stage(p,.60,.78)
    local flood=wave1*.72+wave2*.28
    e.tideFront=-5.8+11.6*flood
    e.tide:SetEnabledRecursive(flood>.001 and p<.97)
    local y=.64+.29*stage(p,.52,.80)
    -- The broad incoming sea reaches the bottle before its contained water
    -- takes over, at the same surface height (no sudden raised water slab).
    w.bottleWater.node:SetEnabledRecursive(p>.70)
    w.bottleWater.node.position=Vector3(0,y-BottleWater.LEVEL,0)
    e.tideFrame=(e.tideFrame or 0)+math.max(0,dt)
    if flood>.001 and e.tideFrame>=1/30 then
        e.tideFrame=0
        local seaTime=w.seaBackdrop.time
        local back=-5.8
        local front=math.max(back+0.4,math.min(5.8,e.tideFront))
        local span=math.max(0.4,front-back)
        local index=0
        local function put(px,py,pz,whiteness)
            local v=e.tideMesh:GetVertex(0,index) index=index+1
            v.position=Vector3(px,py,pz)
            local c=Sea.ColorAt(w.camera:WorldToScreenPoint(Vector3(px,py,pz)).y)
            if whiteness>0 then c=c:Lerp(Color(1,1,1),math.min(1,whiteness)) end
            v.color=c:ToUInt()
        end
        for r=0,e.tideRows-1 do
            for c=0,e.tideCols-1 do
                local x0=-8.5+17*c/e.tideCols
                local x1=-8.5+17*(c+1)/e.tideCols
                local z0=back+span*r/e.tideRows
                local z1=back+span*(r+1)/e.tideRows
                -- 前锋浪头：越靠近涌进前沿起伏越猛、颜色越白。
                local crest=math.max(0,(r+.5)/e.tideRows-.55)/.45
                crest=crest*crest
                local swell=Sea.Swell(x0,z0,seaTime)*(.55+crest)
                local lift=crest*.24*(.6+.4*math.sin(seaTime*3.1+z0*1.9))
                local whiteness=crest*.6
                for _,pt in ipairs({{x0,z0},{x0,z1},{x1,z1},{x0,z0},{x1,z1},{x1,z0}}) do
                    put(pt[1],y+swell+lift,pt[2],whiteness)
                end
            end
        end
        -- 前锋白沫线与跳跃泡沫块。
        local foamIndex=e.tideRows*e.tideCols*6
        local function putFoam(px,py,pz,wid,dep,shade)
            for _,pt in ipairs({{px-wid,py,pz-dep},{px-wid,py,pz+dep},{px+wid,py,pz+dep},
                {px-wid,py,pz-dep},{px+wid,py,pz+dep},{px+wid,py,pz-dep}}) do
                local v=e.tideMesh:GetVertex(0,foamIndex) foamIndex=foamIndex+1
                v.position=Vector3(pt[1],pt[2],pt[3])
                v.color=Sea.ColorAt(w.camera:WorldToScreenPoint(Vector3(pt[1],pt[2],pt[3])).y,shade):ToUInt()
            end
        end
        for f=0,9 do
            local x=-8+16*(f+.5)/10
            local zig=.18*math.sin(f*2.2+seaTime*2.6)
            local fy=y+.15+.11*math.sin(seaTime*3.4+f*1.3)
            putFoam(x,fy,front+zig,.32,.06,.07)
        end
        for f=0,9 do
            local x=-7.6+15.2*f/9
            local bob=.18+.15*math.abs(math.sin(seaTime*2.6+f*1.05))
            putFoam(x,y+bob,front-.35-.5*((f*.37)%1),.17+((f*.53)%1)*.15,.17,.03)
        end
        e.tideMesh:Commit()
    end
    e.phase=p<.18 and 1 or p<.42 and 2 or p<.76 and 3 or 4
    return p>=1
end
return Ending
