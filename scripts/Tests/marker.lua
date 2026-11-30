-- 使用 -demo-qa 验证心声并入气泡与提示马克笔底版。
local a=_G.NearSightQA.api
V.atFrame(2,function()
    a.enter(1,false)
    a.state:Level(1).mapOpened=true
    a.clarity(100,true)
    a.game.stable=1 a.game.released=true a.game.pointerDown=false
    a.world:SetYaw(a.world.defaultYaw)
end)
V.atFrame(30,function()
    V.assert(a.hud.mapBubble~=nil and a.hud.mapBubble:IsVisible(),"地图气泡已显示")
    local lines={}
    for _,line in ipairs(a.hud.mapBubble.wordLines) do lines[#lines+1]=line:GetText() end
    local all=(table.concat(lines,"|")):gsub("[|%s]","")
    V.assert(all:find("沿地图的路线",1,true)~=nil,"气泡显示正文")
    V.assert(all:find("林间的路，会通向哪里呢",1,true)~=nil,"心声以（心声）格式并入气泡")
    V.assert(a.hud.guideMarker:IsVisible(),"引导提示底版已显示")
    print("[心声合并] 气泡内心声与提示底版渲染检查完成")
end)
