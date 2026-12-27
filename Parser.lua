-- 채팅 한 줄을 입찰 / 포기 / 무관으로 판정한다. (게임 API를 쓰지 않는 순수 로직)
local _, ns = ...
local P = {}
ns.Parser = P

local function trim(s)
    s = s:gsub("^%s+", "")
    s = s:gsub("%s+$", "")
    return s
end

local BID_PATTERNS = {
    "^([%d,]+)$",
    "^([%d,]+)%s*골$",
    "^([%d,]+)%s*골드$",
    "^([%d,]+)%s*g$",
    "^([%d,]+)%s*gold$",
}

-- 반환: "bid", 금액(골드)  |  "giveup"  |  nil
function P.Parse(text)
    if type(text) ~= "string" then return nil end
    local s = trim(text)
    if s == "" then return nil end
    local low = s:lower()
    if low == "gg" or s == "ㅈㅈ" then return "giveup" end
    for _, pat in ipairs(BID_PATTERNS) do
        local num = low:match(pat)
        if num then
            num = num:gsub(",", "")
            if #num == 0 or #num > 7 then return nil end
            local n = tonumber(num)
            if n and n > 0 then return "bid", n end
            return nil
        end
    end
    return nil
end
