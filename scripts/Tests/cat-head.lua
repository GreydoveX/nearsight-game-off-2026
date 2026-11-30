local a=_G.NearSightQA.api
V.atFrame(2,function()
    a.enter(6,false)
    local rig=a.world.catPose
    local head=rig.model:GetSkeleton():GetBone("bone_3")
    print("[猫头] 初始="..tostring(head.initialRotation).." 站立="..tostring(rig.states.Stand.animation:GetTrack("bone_3"):GetKeyFrame(0).rotation))
    a.world:CatJourney(3/13.8)
    a.world.target=rig.root.position+Vector3(0,.65,0)-Vector3(0,0,-2)
    a.world:SetViewSize(3.0) a.world:SetYaw(270)
    for _,node in ipairs(a.world.root:GetChildren()) do
        if node~=rig.root then node:SetDeepEnabled(false) end
    end
    a.clarity(100,true)
end)
