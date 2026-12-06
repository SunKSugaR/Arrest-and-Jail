local Layout = {}
Layout.anchors = {
    jail = {x=0, y=.10, z=.04, yaw=0},
    bed = {x=-1.30, y=.88, z=.04, yaw=-90},
    gate = {x=0, y=-1.72, z=.04, yaw=180},
    release = {x=0, y=-3.85, z=.04, yaw=180},
    nativeBed = {x=-2.15, y=1, z=.04, yaw=180},
    nativeDoor = {x=.75, y=-2.67, z=.04, yaw=0},
    hinge = {x=-.68, y=-2.67, z=0, yaw=0},
}
Layout.severeAnchors = {
    jail = {x=.7,y=-.25,z=.04,yaw=0},
    bed = {x=.15,y=.35,z=.04,yaw=-90},
    gate = {x=0,y=-1.02,z=.04,yaw=180},
    release = {x=0,y=-3.15,z=.04,yaw=180},
    nativeBed = {x=-1,y=.45,z=.04,yaw=180},
    nativeDoor = {x=.75,y=-1.97,z=.04,yaw=0},
}

function Layout.forFacility(id) return id==2 and Layout.severeAnchors or Layout.anchors end

function Layout.world(origin, point)
    local angle = math.rad(origin.yaw)
    local c, s = math.cos(angle), math.sin(angle)
    return {x=origin.x + point.x*c - point.y*s,
        y=origin.y + point.x*s + point.y*c,
        z=origin.z + point.z, yaw=origin.yaw + (point.yaw or 0)}
end

function Layout.crossedExit(origin,previous,current,facilityId)
    local a=math.rad(origin.yaw)
    local c,s=math.cos(a),math.sin(a)
    local function localPoint(p)
        local dx,dy=p.x-origin.x,p.y-origin.y
        return dx*c+dy*s,dy*c-dx*s,p.z-origin.z
    end
    local x,y,z=localPoint(previous)
    local nx,ny,nz=localPoint(current)
    local boundary=Layout.forFacility(facilityId).release.y
    if y<=boundary or ny>boundary or (nx-x)^2+(ny-y)^2+(nz-z)^2>16 then return false end
    local t=(boundary-y)/(ny-y)
    return math.abs(x+(nx-x)*t)<=1.25 and math.abs(z+(nz-z)*t)<1.5
end

function Layout.snapshot(origin,facilityId)
    local data = {prisonMode=1,facilityId=facilityId or 1, roomOrigin={x=origin.x,y=origin.y,z=origin.z,yaw=origin.yaw}}
    for _, name in ipairs({'jail','bed','gate','release'}) do
        data[name] = Layout.world(origin, Layout.forFacility(facilityId)[name])
    end
    return data
end

return Layout
