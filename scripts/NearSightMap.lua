-- Pixel-map artwork stays on the paper; zoom reveals detail without opening a panel.
local Map={}
local textures
local loading=false
local waiting={}

function Map.Preload(callback)
    if textures then if callback then callback(textures) end return end
    if callback then waiting[#waiting+1]=callback end
    if loading then return end
    loading=true
    cache:GetResourceAsync("Texture2D","Textures/NearSight/world-map-v020.png",function(resource)
        local texture=resource --[[@as Texture2D?]]
        loading=false
        if not texture or texture.width<256 then print("[NearSightMap] 地图贴图尚未就绪") return end
        texture:SetFilterMode(FILTER_BILINEAR)
        -- 直接使用资源贴图，避免运行时 Image->Texture2D 缩小时出现黑色采样。
        textures={texture,texture,texture,texture,texture,texture,texture}
        print(string.format("[NearSightMap] 地图贴图已加载：%dx%d",texture.width,texture.height))
        local callbacks=waiting waiting={}
        for _,ready in ipairs(callbacks) do ready(textures) end
    end)
end
function Map.Build(w)
    w.mapReady,w.mapShown=false,false
    local sheet=w.root:CreateChild("HeldPixelMap")
    sheet.position=Vector3(0,2.3,-.8) sheet.rotation=Quaternion(55,0,0) sheet:SetScale(.64)
    local mat=Material:new()
    mat:SetTechnique(0,cache:GetResource("Technique","Techniques/NoTextureUnlit.xml"))
    mat.cullMode=CULL_CCW
    mat:SetShaderParameter("MatDiffColor",Variant(Color(.94,.93,.81,1)))
    local page=sheet:CreateComponent("CustomGeometry") page:BeginGeometry(0,TRIANGLE_LIST)
    for _,span in ipairs({{-1.2,0},{0,1.2}}) do
        for _,p in ipairs({{span[1],-.8},{span[1],.8},{span[2],.8},{span[1],-.8},{span[2],.8},{span[2],-.8}}) do
            page:DefineVertex(Vector3(p[1],math.abs(p[1])*.08,p[2])) page:DefineNormal(Vector3.UP)
            page:DefineTexCoord(Vector2(.5-p[1]/2.4,.5+p[2]/1.6))
        end
    end
    page:Commit() page:SetMaterial(mat) page.castShadows=false
    local back=sheet:CreateChild("BlankPaperBack"):CreateComponent("CustomGeometry")
    back:BeginGeometry(0,TRIANGLE_LIST)
    for _,span in ipairs({{-1.2,0},{0,1.2}}) do
        for _,p in ipairs({{span[1],-.8},{span[2],.8},{span[1],.8},{span[1],-.8},{span[2],-.8},{span[2],.8}}) do
            back:DefineVertex(Vector3(p[1],math.abs(p[1])*.08-.008,p[2])) back:DefineNormal(-Vector3.UP)
        end
    end
    back:Commit()
    local paper=Material:new() paper:SetTechnique(0,cache:GetResource("Technique","Techniques/NoTextureUnlit.xml"))
    paper:SetShaderParameter("MatDiffColor",Variant(Color(.94,.93,.81,1))) paper.cullMode=CULL_CCW
    back:SetMaterial(paper) back.castShadows=false
    w.objects.map,w.mapMaterial=sheet,mat
    Map.Preload(function(readyTextures)
        if w.level~=1 or w.objects.map~=sheet then return end
        w.mapTextures,w.mapReady,w.mapDetail=readyTextures,true,nil
        mat:SetTechnique(0,cache:GetResource("Technique","Techniques/DiffUnlit.xml"))
        mat:SetShaderParameter("MatDiffColor",Variant(Color(1,1,1,1)))
        mat:SetTexture(TU_DIFFUSE,readyTextures[2])
    end)
    -- Forest icon in the generated artwork, UV (0.16, 0.65).
    local marker=sheet:CreateChild("ForestDestination") marker.position=Vector3(.816,.10,.24)
    for _,p in ipairs({{-.12,0,.035,.24},{.12,0,.035,.24},{0,-.12,.24,.035},{0,.12,.24,.035}}) do
        w:Mesh(marker,"DestinationCorner","box",Vector3(p[1],.03,p[2]),Vector3(p[3],.025,p[4]),"gold")
    end
    marker:SetEnabledRecursive(false) w.objects.mapMark=marker
    w:Hotspot("map","林间目的地",marker.worldPosition,marker,.25,w.spawn)
    sheet:SetDeepEnabled(false)
end
-- Called after the animation worker has submitted the current frame's bones.
function Map.UpdateHeld(w)
    if w.level~=1 or not w.player or not w.locomotion or not w.objects.map then return end
    local shown=w.locomotion:IsHoldingReady()
    if shown~=w.mapShown then
        w.mapShown=shown
        w.objects.map:SetDeepEnabled(shown)
        -- 整树恢复时不要提前亮起目的地，仍由可读性检查控制标记。
        w.objects.mapMark:SetDeepEnabled(false)
    end
    if not shown then return end
    local skeleton=w.locomotion.model:GetSkeleton()
    local left,right=skeleton:GetBone("L_Hand"),skeleton:GetBone("R_Hand")
    if not left or not right then return end
    local lp,rp=left:GetFinalWorldTransform():Translation(),right:GetFinalWorldTransform():Translation()
    local grip=(lp+rp)*.5
    local span=rp-lp --[[@as Vector3]]
    local scale=span:Length()/2.0*1.65
    local rotation=w.player.worldRotation*Quaternion(35,0,0)
    w.objects.map:SetScale(scale)
    w.objects.map.worldRotation=rotation
    w.objects.map.worldPosition=grip-rotation*Vector3(0,.06*scale,.8*scale)
    for _,h in ipairs(w.hotspots) do
        if h.id=="map" then h.position=w.objects.mapMark.worldPosition h.approach=w.player.worldPosition end
    end
end
function Map.Ready(w,zoom,clarity)
    w.mapReadinessOccluder=""
    w.mapVisibleFraction=0
    local function blocked(reason) w.mapReadinessReason=reason return false end
    if not w.mapReady then return blocked("loading") end
    if not w.locomotion or not w.locomotion:IsHoldingReady() or not w.mapShown then return blocked("holding") end
    if clarity<99.9 then return blocked("clarity") end
    if zoom<1.45 then return blocked("small") end
    ---@type Node|nil
    local sheet=w.objects.map
    if not sheet then return blocked("loading") end
    ---@type Camera
    local camera=w.camera
    -- Equal-area cell centres estimate the visible paper. Clipping and body
    -- occlusion share one budget: three quarters visible is enough, and no
    -- single corner, sample or arbitrary camera-angle margin vetoes the view.
    local octree=w.scene:GetComponent("Octree")
    local visible,clipped,occluded=0,0,0
    for column=0,3 do for row=0,3 do
        local x,z=-1.2+(column+.5)*.6,-.8+(row+.5)*.4
        local target=sheet:LocalToWorld(Vector3(x,math.abs(x)*.08,z))
        local projected=camera:WorldToScreenPoint(target)
        local screenRay=camera:GetScreenRay(projected.x,projected.y)
        ---@type Vector3
        local delta=target-screenRay.origin
        ---@type Vector3
        local frontNormal=sheet.worldRotation*Vector3(x<0 and .08 or -.08,1,0):Normalized()
        if projected.x<0 or projected.x>1 or projected.y<0 or projected.y>1
            or delta:DotProduct(screenRay.direction)<=0 then clipped=clipped+1
        elseif frontNormal:DotProduct(-screenRay.direction)>0 then
            local distance=delta:Length()
            local hidden=false
            local hits=octree:Raycast(Ray(screenRay.origin,delta:Normalized()),RAY_TRIANGLE,distance,DRAWABLE_GEOMETRY)
            for _,hit in ipairs(hits) do
                if hit.drawable and hit.distance<distance-.025 then
                    local node=hit.drawable.node local paper=false
                    while node do
                        if node==sheet then paper=true break end
                        node=node.parent
                    end
                    if not paper then
                        if w.mapReadinessOccluder=="" then w.mapReadinessOccluder=hit.drawable.node.name end
                        hidden=true break
                    end
                end
            end
            if hidden then occluded=occluded+1 else visible=visible+1 end
        end
    end end
    w.mapVisibleFraction=visible/16
    if visible<12 then return blocked(occluded>0 and "occluded" or clipped>0 and "clipped" or "back") end
    w.mapReadinessReason="ready"
    return true
end
function Map.Update(w,zoom,clarity)
    if w.level~=1 or not w.mapMaterial or not w.mapReady then return end
    local index=math.max(1,math.min(7,math.floor((zoom-.75)/.17)+1))
    if index~=w.mapDetail then
        w.mapDetail=index w.mapMaterial:SetTexture(TU_DIFFUSE,w.mapTextures[index])
    end
    w.objects.mapMark:SetEnabledRecursive(Map.Ready(w,zoom,clarity))
end
return Map
