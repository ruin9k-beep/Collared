-- Collared: turning tables into text for addon messages and back.
--   ns.Serialize(value) -> string
--   ns.Deserialize(string) -> value, or nil if it's not valid
-- Strings, numbers, booleans and tables (nested). The text can hold any
-- character; Net.lua makes it safe to send.

local ns = Collared

-- out.n counts the pieces: ns.len (table.getn on 1.12) would walk the
-- whole table on every append.
local function put(out, piece)
    local n = out.n + 1
    out.n = n
    out[n] = piece
end

local function ser(v, out)
    local t = type(v)
    if t == "string" then
        put(out, "s" .. string.len(v) .. ":" .. v)
    elseif t == "number" then
        if v == math.floor(v) and v > -1e15 and v < 1e15 then
            -- %.0f, not %d: %d overflows past 2^31 on 1.12
            put(out, "i" .. string.format("%.0f", v) .. ";")
        else
            put(out, "n" .. string.format("%.6g", v) .. ";")
        end
    elseif t == "boolean" then
        put(out, v and "T" or "F")
    elseif t == "table" then
        put(out, "{")
        -- array part first, in order, then the rest sorted (steady output)
        local n = ns.len(v)
        for i = 1, n do ser(i, out); ser(v[i], out) end
        local keys, nk = {}, 0
        for k in pairs(v) do
            if not (type(k) == "number" and k >= 1 and k <= n and k == math.floor(k)) then
                nk = nk + 1
                keys[nk] = k
            end
        end
        table.sort(keys, function(a, b)
            local ta, tb = type(a), type(b)
            if ta ~= tb then return ta < tb end
            return a < b
        end)
        for i = 1, nk do
            local k = keys[i]
            local kv = v[k]
            local kt = type(kv)
            if kt == "string" or kt == "number" or kt == "boolean" or kt == "table" then
                ser(k, out); ser(kv, out)
            end
        end
        put(out, "}")
    else
        put(out, "Z")
    end
end

function ns.Serialize(v)
    local out = { n = 0 }
    ser(v, out)
    return table.concat(out, "", 1, out.n)
end

local function de(s, pos, depth)
    depth = (depth or 0) + 1
    if depth > 64 then error("too deep") end
    local c = string.sub(s, pos, pos)
    if c == "s" then
        local colon = string.find(s, ":", pos + 1, true)
        if not colon then error("bad string") end
        local len = tonumber(string.sub(s, pos + 1, colon - 1))
        if not len then error("bad length") end
        local str = string.sub(s, colon + 1, colon + len)
        if ns.len(str) ~= len then error("short string") end
        return str, colon + len + 1
    elseif c == "i" or c == "n" then
        local semi = string.find(s, ";", pos + 1, true)
        if not semi then error("bad number") end
        local num = tonumber(string.sub(s, pos + 1, semi - 1))
        if not num then error("bad number") end
        return num, semi + 1
    elseif c == "T" then
        return true, pos + 1
    elseif c == "F" then
        return false, pos + 1
    elseif c == "Z" then
        return nil, pos + 1
    elseif c == "{" then
        local t = {}
        pos = pos + 1
        local guard = 0
        while string.sub(s, pos, pos) ~= "}" do
            if pos > ns.len(s) then error("unclosed table") end
            local k, v
            k, pos = de(s, pos, depth)
            v, pos = de(s, pos, depth)
            if k ~= nil then t[k] = v end
            guard = guard + 1
            if guard > 5000 then error("table too long") end
        end
        return t, pos + 1
    end
    error("bad type " .. tostring(c))
end

function ns.Deserialize(s)
    if type(s) ~= "string" or s == "" then return nil end
    local ok, v, pos = pcall(de, s, 1)
    if not ok then return nil end
    return v
end
