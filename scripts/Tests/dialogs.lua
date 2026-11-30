-- 使用 -demo-qa -validate-test 验证统一弹窗样式，不写玩家存档。
local a=_G.NearSightQA.api
local function open(kind,data)
    a.hideCard()
    a.hud:ShowCard(kind,data or {})
    V.assert(a.hud.card~=nil and a.hud.card:IsOpen(),kind.."弹窗已打开")
end
V.atFrame(2,function()
    a.enter(1,false)
    open("pause")
    open("settings")
    V.assert(a.hud.cardBody~=nil and #a.hud.cardBody:GetChildren()>=4,"设置页包含三个偏好项和操作指南")
    open("achievements",{list=require("NearSightState").achievementList,unlocked=a.state.achievements})
    V.assert(#a.hud.cardBody:GetChildren()>=4,"成就页包含统计和成就条目")
    open("confirm")
end)
