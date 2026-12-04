local Police={}
Police.__index=Police
function Police.new(api,config)
    return setmetatable({api=api,config=config},Police)
end
function Police:reset()
    if self.bridge then self.bridge:Reset() end
    self.bridge=nil
    self.warned=false
end
function Police:update()
    if not self.api:canAct() or (self.api.nativeSleep and self.api.nativeSleep:active()) then self:reset();return end
    local state=self.api:readState()
    local accepted=state.phase==3
    local pursuit=self.config.policeControlAI and self.config.knockdownArrest and state.phase==0 and self.api:stars()>0
    if not accepted and not pursuit then self:reset();return end
    self.bridge=self.bridge or self.api:policeBridge()
    if not self.bridge then
        if not self.warned then self.api:notify('警方 AI 桥接未加载，请检查 REDscript 编译日志。');self.warned=true end
        return
    end
    if pursuit and not self.bridge:KnockdownReady() and not self.warned then
        self.api:notify('原版击倒效果缺少玩家数据，警方近战试验已停用；请导出执法单位诊断。')
        self.warned=true
    end
    self.bridge:Tick(self.api:player(),pursuit,accepted,self.config.policeApproachDistance,
        self.config.policeCommandSeconds,self.config.policeRetrySeconds)
end
return Police
