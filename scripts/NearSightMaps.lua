-- v0.19: v0.13 concept silhouettes; retains v0.10 interaction graph and L5/L6 shared courtyard.
local Maps={
[0]={["title"]="瓶中海",["origin"]={6,6},["platforms"]={{["name"]="海面",["x1"]=-6,["x2"]=6,["z1"]=-6,["z2"]=4,["y"]=0,["tier"]="water"}},["stairs"]={},["objects"]={["I"]={["x"]=-1,["y"]=0.4,["z"]=-0.6},["E"]={["x"]=5,["y"]=0.4,["z"]=-0.6}}},
[1]={
    title="背面的地图",origin={6,6},
    platforms={
        {name="船体",x1=-3,x2=3,z1=-5,z2=5,y=0,tier="mid"},
        {name="甲板",x1=-1.6,x2=1.6,z1=-4,z2=4.5,y=.75,tier="low"},
        {name="船尾",x1=-.05,x2=1.6,z1=2.75,z2=4.5,y=1.25,tier="high"},
    },
    stairs={{id="S1",x1=-1.45,x2=-.05,z1=2.75,z2=4.5,low=.75,high=1.25,direction="E"}},
    objects={P={x=0,y=.75,z=0},M={x=0,y=2.4,z=-.85},C0={x=0,y=3.5,z=-5},C1={x=0,y=3.5,z=4.8}},
},
[2]={["title"]="草丛里的钥匙",["origin"]={7,6},["platforms"]={{["name"]="底座",["x1"]=-4,["x2"]=4,["z1"]=-5,["z2"]=5,["y"]=0,["tier"]="low"},{["name"]="搜索",["x1"]=-3,["x2"]=3,["z1"]=-1.6,["z2"]=2.4,["y"]=1.3,["tier"]="mid"},{["name"]="栅栏",["x1"]=-3,["x2"]=3,["z1"]=2.4,["z2"]=5,["y"]=2.6,["tier"]="high"}},["stairs"]={{["id"]="S1",["x1"]=-1.2,["x2"]=1.2,["z1"]=-3.8,["z2"]=-1.6,["low"]=0,["high"]=1.3,["direction"]="S"},{["id"]="S2",["x1"]=0.5,["x2"]=2.9,["z1"]=0.4,["z2"]=2.4,["low"]=1.3,["high"]=2.6,["direction"]="S"}},["objects"]={["I"]={["x"]=-1.9,["y"]=0,["z"]=-4.2},["K"]={["x"]=-1,["y"]=1.3,["z"]=0.2},["G"]={["x"]=0,["y"]=2.6,["z"]=3.8},["E"]={["x"]=0,["y"]=2.6,["z"]=4.7}}},
[3]={["title"]="小镇酒馆",["origin"]={7,6},["platforms"]={{["name"]="低岸",["x1"]=-4.8,["x2"]=4.8,["z1"]=-5.8,["z2"]=5.2,["y"]=0,["tier"]="low"},{["name"]="门前",["x1"]=-4.2,["x2"]=4.2,["z1"]=-2.6,["z2"]=5.2,["y"]=1.15,["tier"]="mid"},{["name"]="酒馆地面",["x1"]=-3.8,["x2"]=3.4,["z1"]=0.4,["z2"]=5.2,["y"]=2.3,["tier"]="high"}},["stairs"]={{["id"]="S1",["x1"]=-0.9,["x2"]=1.7,["z1"]=-4.8,["z2"]=-2.6,["low"]=0,["high"]=1.15,["direction"]="S"},{["id"]="S2",["x1"]=-3.8,["x2"]=-1.8,["z1"]=-1.8,["z2"]=0.4,["low"]=1.15,["high"]=2.3,["direction"]="S"}},["objects"]={["I"]={["x"]=-1.9,["y"]=0,["z"]=-5.1},["D"]={["x"]=-3,["y"]=2.3,["z"]=1.4},["A"]={["x"]=-2.3,["y"]=2.3,["z"]=1.4},["N"]={["x"]=-0.9,["y"]=2.3,["z"]=2.3},["B"]={["x"]=0.9,["y"]=2.3,["z"]=2.3}}},
[4]={["title"]="午后三点",["origin"]={7,6},["platforms"]={{["name"]="低岸",["x1"]=-4.5,["x2"]=-3.4,["z1"]=-4,["z2"]=5,["y"]=0,["tier"]="low"},{["name"]="时钟广场",["x1"]=-3.4,["x2"]=4,["z1"]=-1.8,["z2"]=3,["y"]=1.2,["tier"]="mid"},{["name"]="售票",["x1"]=-3.4,["x2"]=2.4,["z1"]=3,["z2"]=5,["y"]=2.6,["tier"]="high"},{["name"]="码头",["x1"]=0.5,["x2"]=2.9,["z1"]=-4.7,["z2"]=-3.8,["y"]=0,["tier"]="mid"}},["stairs"]={{["id"]="S1",["x1"]=-4.5,["x2"]=-2.7,["z1"]=-1.2,["z2"]=1.2,["low"]=0,["high"]=1.2,["direction"]="E"},{["id"]="S2",["x1"]=-2.3,["x2"]=0,["z1"]=0.7,["z2"]=3,["low"]=1.2,["high"]=2.6,["direction"]="S"},{["id"]="S3",["x1"]=0.5,["x2"]=2.5,["z1"]=-3.8,["z2"]=-1.8,["low"]=1.2,["high"]=0,["direction"]="N"}},["objects"]={["I"]={["x"]=-4.25,["y"]=0,["z"]=-2.1},["T"]={["x"]=0.9,["y"]=2.6,["z"]=3.9},["A"]={["x"]=3.1,["y"]=1.2,["z"]=0.6},["B"]={["x"]=1.8,["y"]=0,["z"]=-4.1},["E"]={["x"]=3.4,["y"]=0.30,["z"]=-4.1}}},
[5]={["title"]="看见连接",["origin"]={12,7},["platforms"]={{["name"]="登岸",["x1"]=-5.5,["x2"]=-2,["z1"]=-3,["z2"]=1,["y"]=0,["tier"]="low"},{["name"]="西观察台",["x1"]=-4.5,["x2"]=-1,["z1"]=-1,["z2"]=1,["y"]=1,["tier"]="mid"},{["name"]="东桥",["x1"]=-0.6,["x2"]=3,["z1"]=-1.2,["z2"]=0.8,["y"]=0.8,["tier"]="mid"},{["name"]="庭院",["x1"]=2,["x2"]=12,["z1"]=-3,["z2"]=6.8,["y"]=0.8,["tier"]="mid"},{["name"]="城门台",["x1"]=4,["x2"]=10,["z1"]=3,["z2"]=6.8,["y"]=2.1,["tier"]="high"},{["name"]="湖上钓台",["x1"]=6,["x2"]=8,["z1"]=-5.5,["z2"]=-3,["y"]=0,["tier"]="low"}},["stairs"]={{["id"]="S1",["x1"]=-3.8,["x2"]=-2,["z1"]=-3,["z2"]=-1,["low"]=0,["high"]=1,["direction"]="S"},{["id"]="S2",["x1"]=5.4,["x2"]=8.6,["z1"]=1,["z2"]=3,["low"]=0.8,["high"]=2.1,["direction"]="S"},{["id"]="S3",["x1"]=6,["x2"]=8,["z1"]=-4.2,["z2"]=-2,["low"]=0.8,["high"]=0,["direction"]="N"}},["objects"]={["I"]={["x"]=-4.7,["y"]=0,["z"]=-2.1},["S"]={["x"]=-2.3,["y"]=1,["z"]=0},["E"]={["x"]=3.4,["y"]=0.8,["z"]=-0.2}}},
[6]={["title"]="守卫与小猫",["origin"]={12,7},["platforms"]={{["name"]="庭院",["x1"]=2,["x2"]=12,["z1"]=-3,["z2"]=6.8,["y"]=0.8,["tier"]="mid"},{["name"]="城门台",["x1"]=4,["x2"]=10,["z1"]=3,["z2"]=6.8,["y"]=2.1,["tier"]="high"},{["name"]="湖上钓台",["x1"]=6,["x2"]=8,["z1"]=-5.5,["z2"]=-3,["y"]=0,["tier"]="low"}},["stairs"]={{["id"]="S2",["x1"]=5.4,["x2"]=8.6,["z1"]=1,["z2"]=3,["low"]=0.8,["high"]=2.1,["direction"]="S"},{["id"]="S3",["x1"]=6,["x2"]=8,["z1"]=-4.2,["z2"]=-2,["low"]=0.8,["high"]=0,["direction"]="N"}},["objects"]={["I"]={["x"]=3.4,["y"]=0.8,["z"]=-0.2},["K"]={["x"]=9,["y"]=0.8,["z"]=-0.4},["G"]={["x"]=6.3,["y"]=2.1,["z"]=4.4},["R"]={["x"]=7,["y"]=0,["z"]=-4.8},["F"]={["x"]=7,["y"]=0,["z"]=-5.2},["D"]={["x"]=7,["y"]=2.1,["z"]=5.6},["E"]={["x"]=7,["y"]=2.1,["z"]=6.4}}}
}
-- Broad, asymmetric shore cuts. Stairs, objectives and walking heights keep their approved coordinates.
local function land(name,x1,x2,z1,z2,y,tier)
    return {name=name,x1=x1,x2=x2,z1=z1,z2=z2,y=y,tier=tier or "low"}
end
local forest=Maps[2].platforms
-- Continuous stone bridge: terrain, visual top and walking height share these bounds.
Maps[5].title="通往古堡"
Maps[5].platforms[2].y=.8
Maps[5].platforms[3].z1,Maps[5].platforms[3].z2=-1,1
Maps[5].stairs[1].high=.8
Maps[5].objects.S.y=.8
table.insert(Maps[5].platforms,land("完整石桥",-1.05,-.55,-1,1,.8,"mid"))
forest[2].x1=-3.35
Maps[2].platforms={land("前岸",-4.4,3.5,-5.2,-3.8,0),land("林间底座",-4,4,-3.8,1.2,0),
    land("后岸",-3.5,4.35,1.2,5.2,0),forest[2],forest[3]}
local tavern=Maps[3].platforms
-- The harbor walking height is the visible timber deck, including its last stair.
Maps[4].platforms[4].y=.09
Maps[4].platforms[4].x2=2.12
Maps[4].objects.B.y=.09
Maps[4].stairs[3].high=.09
tavern[3].x1=-4.8
Maps[3].stairs[2].x1,Maps[3].stairs[2].x2=-4.7,-3.0
Maps[3].objects.N.z,Maps[3].objects.B.z=2.75,2.75
Maps[3].platforms={land("酒馆前岸",-4.6,4.2,-5.9,-3.6,0),land("酒馆侧岸",-5.05,4.8,-3.6,2.3,0),
    land("酒馆后岸",-4.9,4.45,2.3,5.35,0),land("前庭错台",-4.9,3.55,-2.6,-.1,1.15,"mid"),
    land("门前",-4.9,4.2,-.1,5.2,1.15,"mid"),tavern[3]}
for _,level in ipairs({5,6}) do
    for _,r in ipairs(Maps[level].platforms) do if r.name=="庭院" then r.z1=-1 end end
    table.insert(Maps[level].platforms,land("庭院前肩",3,11.2,-3,-1,.8,"mid"))
end
return Maps
