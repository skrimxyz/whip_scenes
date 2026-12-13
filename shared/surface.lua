function SceneSurface(nx, ny, nz, heading)
    local len = math.sqrt(nx * nx + ny * ny + nz * nz)
    if len < 0.5 then return nil end
    nx, ny, nz = nx / len, ny / len, nz / len
    local ux, uy, uz
    if math.abs(nz) > 0.7 then
        local h = math.rad(heading)
        local s = nz > 0 and 1 or -1
        ux, uy, uz = -math.sin(h) * s, math.cos(h) * s, 0.0
    else
        ux, uy, uz = 0.0, 0.0, 1.0
    end
    local d = ux * nx + uy * ny + uz * nz
    ux, uy, uz = ux - nx * d, uy - ny * d, uz - nz * d
    local ulen = math.sqrt(ux * ux + uy * uy + uz * uz)
    if ulen < 0.1 then return nil end
    return { nx = nx, ny = ny, nz = nz, ux = ux / ulen, uy = uy / ulen, uz = uz / ulen }
end

function SceneRight(f)
    return f.uy * f.nz - f.uz * f.ny, f.uz * f.nx - f.ux * f.nz, f.ux * f.ny - f.uy * f.nx
end
