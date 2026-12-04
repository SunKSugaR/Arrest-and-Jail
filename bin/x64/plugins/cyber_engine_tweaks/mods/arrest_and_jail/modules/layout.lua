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

function Layout.world(origin, point)
    local angle = math.rad(origin.yaw)
    local c, s = math.cos(angle), math.sin(angle)
    return {x=origin.x + point.x*c - point.y*s,
        y=origin.y + point.x*s + point.y*c,
        z=origin.z + point.z, yaw=origin.yaw + (point.yaw or 0)}
end

function Layout.snapshot(origin)
    local data = {prisonMode=1, roomOrigin={x=origin.x,y=origin.y,z=origin.z,yaw=origin.yaw}}
    for _, name in ipairs({'jail','bed','gate','release'}) do
        data[name] = Layout.world(origin, Layout.anchors[name])
    end
    return data
end

return Layout
