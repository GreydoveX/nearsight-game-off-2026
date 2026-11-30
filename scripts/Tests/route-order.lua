-- 使用 -demo-qa 验证新关卡顺序的关键跳转与显示序号。
local a=_G.NearSightQA.api
local State=require("NearSightState")
local function ready()
    a.game.stable=1 a.game.released=true a.game.pointerDown=false a.game.clarityDragging=false
end
V.atFrame(2,function()
    V.assert(State.RouteIndex(7)==3 and State.RouteIndex(3)==4 and State.RouteIndex(4)==5
        and State.RouteIndex(5)==6,"显示序号按新顺序排列")
    a.enter(2,false)
    a.state:Level(2).gateOpened=true
    a.world:SetFlag("gateOpened", true)
    local h=a.hotspot("exit")
    a.world:SetPlayer(h.approach)
    a.clarity(100,true) ready()
    a.interact("exit",true)
    print("[顺序诊断] walkable=",a.world:IsWalkable(0,4.7),a.world:IsWalkable(0,4.9),
        "canstep=",a.world:CanStep(0,4.7,0,4.7),a.world:CanStep(0,4.7,0,4.9),
        "hit=",a.world:HitsObstacle(0,4.7),a.world:HitsObstacle(0,4.9),
        "level=",a.game.level,"pending=",a.game.pending,"msg=",a.game.message)
    V.assert(a.game.level==7 or a.game.pending=="exit","开门后前往荷叶之间")
end)
V.atFrame(15,function()
    V.assert(a.world.level==7 and a.hud~=nil,"荷塘场景已加载")
    a.state:Level(7).liliesCrossed=true
    a.world:SetPlayer(Vector3(4,.6,2.8))
    a.clarity(25,true) ready()
    a.interact("exit",true)
    V.assert(a.game.level==3 or a.game.pending=="exit","荷塘小船前往小镇酒馆")
end)
V.atFrame(30,function()
    V.assert(a.game.level==3,"酒馆场景已加载")
    a.enter(4,false)
    a.state:Level(4).departureUnlocked=true
    a.world:SetPlayer(a.hotspot("boat").approach)
    a.game.speaker="boat"
    a.clarity(25,true) ready()
    a.hud:ShowCard("dialogue",State.Dialogue("boat",25,a.state:Level(4)))
    a.action("castle")
end)
V.atFrame(120,function()
    V.assert(a.game.level==5,"登船后直接抵达通往古堡")
    a.state:Reset() a.enter(1,false)
end)
V.atFrame(121,function()
    a.hideCard()
    print("[关卡顺序] 显示序号、开门→荷塘、荷塘→酒馆、登船→石桥检查完成")
end)
