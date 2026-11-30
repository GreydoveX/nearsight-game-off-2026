-- 使用 -demo-qa 驱动结局动画，验证洪水涌入的浪面、前锋与泡沫。
local a=_G.NearSightQA.api
local crestMin,crestMax,frontMax=math.huge,-math.huge,0
V.atFrame(2,function()
    a.enter(9,false)
    a.state:Level(9).flowerCycles=3
    a.state:Level(9).greenhouseEntered=true
    a.clarity(25,true)
    a.game.zoom=0.8
    a.game.stable=1 a.game.released=true a.game.pointerDown=false
    local h=a.hotspot("flowerMap")
    V.assert(h~=nil,"出口热点存在")
    a.world:SetPlayer(h.approach)
end)
V.atFrame(15,function()
    local h=a.hotspot("flowerMap")
    print("[洪水诊断] allowed=",a.allowed(h),"visible=",a.visible(h),
        "mapReady=",tostring(a.world.garden.mapReady),
        "player=",tostring(a.world:GetPlayerPosition()),"busy=",a.game.busy,"card=",a.game.card)
    a.interact("flowerMap",true)
    print("[洪水诊断] after interact: storyEnding=",tostring(a.game.storyEnding),
        "msg=",a.game.message)
    V.assert(a.game.storyEnding==true,"结局动画已开始")
    local e=a.world.storyEnding
    V.assert(e.tideRows==10 and e.tideMesh~=nil and e.tideFoam==20,
        "浪面网格与泡沫已按新结构创建")
end)
for frame=25,480 do
    V.atFrame(frame,function()
        local ok,e=pcall(function() return a.world.storyEnding end)
        if not ok or type(e)~="table" then return end
        local progress=tonumber(e.progress)
        local front=tonumber(e.tideFront)
        if not progress or progress>=1 then return end
        if frame==30 then
            print("[洪水诊断] progress=",string.format("%.2f",progress),
                "front=",tostring(front),"rows=",tostring(e.tideRows),
                "numVertices=",tostring(e.tideMesh and e.tideMesh.numVertices))
        end
        if not front or front<=-5 then return end
        frontMax=math.max(frontMax,front)
        local ok2,v=pcall(e.tideMesh.GetVertex,e.tideMesh,0,(e.tideRows-1)*e.tideCols*6+30)
        if not ok2 or not v then return end
        local vy=tonumber(v.position and v.position.y)
        if vy and vy>0.5 then
            crestMin=math.min(crestMin,vy)
            crestMax=math.max(crestMax,vy)
        end
    end)
end
V.atFrame(500,function()
    V.assert(frontMax>0,"洪峰已推进过花园中心")
    V.assert(crestMax<math.huge and crestMax-crestMin>0.02,"前锋浪头随时间起伏")
    print("[结局洪水] 浪面网格、前锋起伏与两波推进检查完成")
end)
