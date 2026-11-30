-- 使用 -demo-qa -validate-test 执行，不修改玩家存档。
local a=_G.NearSightQA.api
local Sea=require("NearSightSea")
local UI=require("urhox-libs/UI")
V.atFrame(2,function()
    for level=1,9 do
        a.enter(level,false)
        local w=a.world local water=w.chapterSea
        V.assert(water~=nil,"L"..level.."有动态海面")
        local p=water.points[1000]
        Sea.UpdateOpenWater(water,w.camera,0,1)
        local y=p.position.y
        Sea.UpdateOpenWater(water,w.camera,1,1)
        V.assert(math.abs(p.position.y-y)>.001,"L"..level.."海浪随时间变化")
        V.assert(p.position.y<-.6,"海面保持在低岸下方")
        w.seaBackdrop.motion=false
        local t=w.seaBackdrop.time
        w:Update(.1)
        V.assert(w.seaBackdrop.time==t,"减少动态效果时停止海浪")
        w.seaBackdrop.motion=true
    end
    a.enter(0,false)
    V.assert(a.world.chapterSea==nil and a.world.openSea~=nil,"返回开场不会残留关卡海面")
    a.enter(4,false)
    a.state:Add("pen")
    a.hud:Refresh{level=4,clarity=100,inventory=a.state:Inventory(),canPause=true}
end)
V.atFrame(5,function()
    a.hud:Pickup("pen",Vector3(.5,.4,0))
    V.assert(a.hud.pickupCarrier:IsVisible(),"领取立即显示大图标")
    a.hud:Animate(.5)
    V.assert(a.hud.pickupNotice:IsVisible(),"飞行中显示道具名称")
    V.assert(a.hud.pickupData~=nil,"图标不会过早消失")
    a.hud:Animate(.65)
    V.assert(a.hud.pickupHalo:IsVisible(),"到达背包时亮起")
    local bag=a.hud.bagButton:GetAbsoluteLayout()
    V.assertNear(a.hud.pickupHalo.props.left,bag.x+bag.w/2-31,.1,"反馈落在实际背包位置")
    a.hud:Animate(3)
    V.assert(a.hud.pickupData==nil and not a.hud.pickupNotice:IsVisible(),"效果结束后清理")
    a.hud.reducedMotion=true
    a.hud:Pickup("key",Vector3(.5,.4,0)) a.hud:Animate(.1)
    V.assert(not a.hud.pickupCarrier:IsVisible() and a.hud.pickupNotice:IsVisible(),"减少动态效果仍有获得提示")
    a.hud:Animate(3) a.hud.reducedMotion=false
end)
V.atFrame(40,function()
    a.clarity(100,true)
    a.hud:Pickup("pen",Vector3(.5,.42,0))
end)
-- 截图帧计数包含启动过程；固定展示飞入中段，避免截图错过短动画。
for frame=41,165 do
    V.atFrame(frame,function()
        if not a.hud.pickupData then a.hud:Pickup("pen",Vector3(.5,.42,0)) end
        a.hud.pickupData.t=.55
        a.hud:Animate(0)
    end)
end
