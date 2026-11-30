-- -demo-qa -demo-level=7 下验证目的地点击与安全寻路。
local a=_G.NearSightQA.api
V.atFrame(2,function()
    local h=a.hotspot("exit")
    V.assert(h.node==a.world.objects.lilyDestinationBoat,"出口绑定小船")
    V.assert(a.world:IsWalkable(h.approach.x,h.approach.z),"登船接近点在可走岸上")
    a.world:SetPlayer(Vector3(2.5,.6,0))
    a.state:Level(7).liliesCrossed=true
    a.clarity(25,true)
end)
V.atFrame(15,function()
    a.game.stable=1 a.game.released=true
    local h=a.hotspot("exit")
    V.assert(a.visible(h),"小船热点可见")
    local p=a.world.camera:WorldToScreenPoint(h.position)
    local UI=require("urhox-libs/UI")
    a.click(p.x*graphics:GetWidth()/UI.GetScale(),p.y*graphics:GetHeight()/UI.GetScale())
    V.assert(a.game.pending=="exit","点击小船发起岸边寻路")
end)
V.atFrame(220,function()
    V.assert(a.game.level==5,"到达小船后进入通往古堡关卡")
    print("[荷塘小船] 点击、岸边寻路和过关检查完成")
end)
