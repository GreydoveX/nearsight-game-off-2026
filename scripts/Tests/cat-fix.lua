-- 使用 -demo-qa 复现报错调用链（BuildL5→Cat）并验证头部校正克隆生效。
local a=_G.NearSightQA.api
local rig
local function footPosition()
    local bone=rig.model:GetSkeleton():GetBone("bone_5")
    return bone:GetFinalWorldTransform():Translation()
end
V.atFrame(2,function()
    -- 报错栈：BuildL5 → CastleGarden → Cat → AddKeyFrame；加载 L5 本身即回归。
    a.enter(5,false)
    rig=a.world.catPose
    V.assert(rig~=nil and rig.model~=nil,"L5 加载完成且猫已创建")
    local original=cache:GetResource("Animation","Animations/Cat/CatWalk.ani")
    V.assert(rig.states.Walk.animation~=original,"行走使用克隆动画而非共享资源")
    local fixed=rig.states.Walk.animation:GetTrack("bone_3"):GetKeyFrame(0).rotation
    local raw=original:GetTrack("bone_3"):GetKeyFrame(0).rotation
    V.assert((fixed.w~=raw.w or fixed.x~=raw.x or fixed.y~=raw.y or fixed.z~=raw.z),
        "行走头骨轨道已左乘校正")
    local climbRaw=cache:GetResource("Animation","Animations/Cat/CatClimb.ani"):GetTrack("bone_3"):GetKeyFrame(0).rotation
    local climbFixed=rig.states.Climb.animation:GetTrack("bone_3"):GetKeyFrame(0).rotation
    V.assert((climbFixed.w~=climbRaw.w or climbFixed.x~=climbRaw.x), "爬台阶头骨轨道已左乘校正")
    local stand=rig.states.Stand.animation:GetTrack("bone_3"):GetKeyFrame(0).rotation
    V.assert(stand.w==raw.w and stand.z==raw.z,"站立保持原始头部姿势")
end)
V.atFrame(10,function()
    -- 行走播放两相，确认克隆动画正常驱动骨骼。
    a.world:PoseCat(1,0,0,0)
    a.world.seaBackdrop.motion=true
end)
local phaseA
V.atFrame(15,function() phaseA=footPosition() a.world:PoseCat(1,math.pi,0,0) end)
V.atFrame(20,function()
    local phaseB=footPosition()
    V.assert((phaseA.x-phaseB.x)*(phaseA.x-phaseB.x)+(phaseA.y-phaseB.y)*(phaseA.y-phaseB.y)
        +(phaseA.z-phaseB.z)*(phaseA.z-phaseB.z)>1e-6,"克隆行走动画正常播放驱动骨骼")
    a.enter(6,false)
    V.assert(a.world.catPose~=nil,"L6 守卫场景猫同样正常创建")
    print("[猫修复] 报错调用链 L5 加载、克隆校正、播放驱动与 L6 创建检查完成")
end)
