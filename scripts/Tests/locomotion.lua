-- 通过 -validate-test 加载；独立测试场景不读写玩家存档。
local World=require("NearSightWorld")
local Map=require("NearSightMap")
local w
local reference={}
local bones={"L_Upperarm","R_Upperarm","L_Hand","R_Hand","L_Thigh","R_Thigh","L_Foot","R_Foot"}
local function settle()
    for _=1,90 do w:Update(1/60) end
end
local function walk()
    local origin=w.player.worldPosition
    for i=1,60 do
        w:MovePlayerAlongAction(origin+Vector3(.01*i,0,0))
        w:Update(1/60)
    end
    V.assert(w.locomotion.holdWeight==0,"行走时持图权重应归零")
    V.assert(w.locomotion.walk.weight>.99,"行走权重应充分生效")
    w.locomotion.walk:SetTime(.15)
    w.locomotion.walk:SetWeight(1)
end
local function pose()
    local result={}
    for _,name in ipairs(bones) do
        local b=w.locomotion.model:GetSkeleton():GetBone(name)
        V.assert(b~=nil,"骨骼存在："..name)
        result[name]=w.locomotion.model.node:WorldToLocal(b:GetFinalWorldTransform():Translation())
    end
    return result
end
V.atFrame(2,function()
    w=World.New()
    w:Load(1,{})
    renderer:SetViewport(0,Viewport(w.scene,w.camera))
    w.locomotion.model.updateInvisible=true
    w.locomotion.model.animationLodBias=0
    settle()
end)
V.atFrame(3,function()
    Map.UpdateHeld(w)
    V.assert(w.locomotion:IsHoldingReady(),"L1停稳后恢复持图")
    V.assert(w.mapShown and w.objects.map:IsEnabled(),"持图完成后纸张可见")
    w:MovePlayerAlongAction(w.player.worldPosition+Vector3(.01,0,0))
    V.assert(not Map.Ready(w,2,100),"移动发生后同帧不可读图")
    w:Update(1/60)
    Map.UpdateHeld(w)
    V.assert(not w.mapShown and not w.objects.map:IsEnabled(),"起步立即收起地图")
    w:Update(1/60)
    V.assert(not w.locomotion:IsHoldingReady(),"路径点的一帧空隙不应恢复持图")
    walk()
end)
V.atFrame(4,function()
    reference=pose()
    settle()
end)
V.atFrame(5,function()
    Map.UpdateHeld(w)
    V.assert(w.locomotion:IsHoldingReady() and w.mapShown,"走后停稳重新读图")
    V.assert(w.locomotion.walk.weight==0,"停止后步态归零")
    -- 验证已恢复的纸张仍可通过原来的正面可读性检查。
    local readable=false
    for yaw=0,350,10 do
        w:SetYaw(yaw)
        if Map.Ready(w,2,100) then readable=true break end
    end
    V.assert(readable,"停稳后至少一个正面视角可读图")
end)
for level=2,9 do
    local frame=6+(level-2)*3
    V.atFrame(frame,function()
        w:Load(level,{})
        w.locomotion.model.updateInvisible=true
        w.locomotion.model.animationLodBias=0
        settle()
        V.assert(w.locomotion.holdWeight==0 and w.locomotion.unlock.weight==0,"L"..level.."不残留动作覆盖")
        V.assert(w.locomotion.walk.animation.numTracks==41,"L"..level.."行走轨道完整")
        walk()
    end)
    V.atFrame(frame+1,function()
        local current=pose()
        for _,name in ipairs(bones) do
            V.assertNear((current[name]-reference[name]):Length(),0,.002,"L"..level.."与L1相同步态骨骼："..name)
        end
        w.locomotion:Unlock()
        for _=1,90 do w:Update(1/60) end
        V.assert(w.locomotion.unlock.weight==0 and w.locomotion.actionTime<0,"L"..level.."开锁结束释放覆盖")
    end)
end
V.atFrame(32,function()
    w:Load(1,{})
    settle()
end)
V.atFrame(33,function()
    Map.UpdateHeld(w)
    V.assert(w.mapShown and w.locomotion:IsHoldingReady(),"重进L1可恢复读图")
    w:Load(0,{})
    V.assert(w.locomotion==nil,"标题场景不残留玩家移动状态")
    print("[动作回归] L1-L9步态、起停、持图恢复、开锁释放和重进场景检查完成")
end)
local standing={}
V.atFrame(34,function()
    w:Load(1,{})
    settle()
end)
V.atFrame(35,function()
    standing=pose()
    walk()
    Map.UpdateHeld(w)
    w.target=w.player.worldPosition+Vector3(0,1.2,0)
    w:SetViewSize(4.6)
    w:SetYaw(236)
end)
V.atFrame(36,function()
    local walking=pose()
    V.assert((walking.L_Foot-standing.L_Foot):Length()>.01,"行走实际改变左脚骨骼姿势")
    V.assert((walking.R_Hand-standing.R_Hand):Length()>.01,"行走实际释放右手摆臂")
    V.assert(not w.objects.map:IsEnabled(),"行走截图中地图隐藏")
end)
