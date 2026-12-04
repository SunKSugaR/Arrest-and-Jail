local Custody=require('modules/custody')
local function fixture()
    local b={phase=0,result=0,calls=0,returns=0,requests=0}
    function b:Phase()return self.phase end
    function b:Pending()return self.phase~=0 end
    function b:Store()self.calls=self.calls+1;return self.result end
    function b:Return()self.returns=self.returns+1;return self.result end
    function b:BeginReturn()self.requests=self.requests+1;self.phase=3 end
    function b:Problem()return 'injected_failure' end
    function b:Summary()return 'test' end
    local a={b=b,state={phase=0},notices=0}
    function a:custodyBridge()return self.b end
    function a:player()return {} end
    function a:notify(t)self.notices=self.notices+1;self.message=t end
    function a:readState()return self.state end
    return Custody.new(a),a,b
end
do
    local c,a,b=fixture();b.result=2
    assert(c:store()==0 and b.calls==8) -- bounded progress even with a huge inventory
    b.result=0;assert(c:store()==0 and b.calls==9) -- waiting never spins
    b.result=-1;assert(c:store()==-1 and b.calls==10)
    b.result=1;assert(c:store()==1)
    a.b=nil;assert(c:store()==-1);assert(not c:restore())
end
do
    local c,a,b=fixture();b.phase=2;b.result=2
    assert(not c:restore());assert(b.returns==8 and b.requests==1)
    b.result=-1;assert(not c:restore());assert(b.requests==1) -- don't silently clear latched errors
    b.result=1;assert(c:restore());assert(b.requests==1)
end
do
    local c,a,b=fixture();b.phase=2
    c:update({phase=1,custodyPolicy=1});assert(b.returns==0)
    c:update({phase=3,custodyPolicy=1});assert(b.returns==0)
    c:update({phase=0});assert(b.requests==1 and b.returns==1)
    local n=a.notices;c:update({phase=0});assert(a.notices==n)
end
do
    local c,a,b=fixture();b.phase=2
    c:update({phase=1,custodyPolicy=0});assert(b.requests==1) -- failed booking/old sentence
    a.state={phase=1};c:retry();assert(b.requests==1)
    a.state={phase=2};c:retry();assert(b.requests==2)
end
do
    local c,a,b=fixture();b.phase=2;assert(c:pending())
    local _,a2,b2=fixture();a.b=b2
    assert(not c:pending());c:update({phase=0});assert(b2.returns==0 and b.returns==0)
end
print('Custody: bounded batching, latched failure, explicit retry, rollback recovery, old-save handling and fresh system lookup passed; native transfers require gameplay testing')
