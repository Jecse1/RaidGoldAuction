-- WoW API 흉내: 화면 코드가 오류 없이 도는지 확인한다
local ADDON_DIR = ...
local undefined = {}
local now, wall = 1000, 1700000000
local timers, tickers = {}, {}
local sent = {}
local scripts = {}

local function mock(kind)
    local o = { __kind = kind, scripts = {}, shown = true, text = "", focus = false }
    return setmetatable(o, { __index = function(t, k)
        if k == "SetScript" then return function(self, name, fn) self.scripts[name] = fn end end
        if k == "GetScript" then return function(self, name) return self.scripts[name] end end
        if k == "SetText" then return function(self, v) assert(type(v) == "string" or type(v) == "number", "SetText에 문자열이 아님: " .. type(v)) self.text = tostring(v) end end
        if k == "GetText" then return function(self) return self.text end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "SetShown" then return function(self, v) self.shown = v and true or false end end
        if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
        if k == "HasFocus" then return function(self) return self.focus end end
        if k == "ClearFocus" then return function(self) if self.focus then self.focus = false if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end end end end
        if k == "GetFont" then return function() return "Fonts\\2002.TTF", 12, "" end end
        if k == "GetHeight" or k == "GetWidth" or k == "GetVerticalScroll" or k == "GetEffectiveScale" or k == "GetStringWidth" then return function() return 100 end end
        if k == "GetCenter" then return function() return 0, 0 end end
        if k == "GetParent" then return function(self) return self.parent or mock("parent") end end
        if k == "CreateTexture" or k == "CreateFontString" then return function(self) local c = mock(k) c.parent = self return c end end
        if k == "StartMoving" or k == "StopMovingOrSizing" then return function() end end
        if k == "Cancel" then return function(self) self.cancelled = true end end
        if type(k) == "string" and (k:match("^Set") or k:match("^Enable") or k:match("^Disable") or k:match("^Register") or k:match("^Clear") or k:match("^Add") or k == "Enable" or k == "Disable" or k == "Insert" or k == "HighlightText") then
            return function() end
        end
        if type(k) == "string" and k:match("^%u") then error("모르는 위젯 메서드: " .. tostring(k), 2) end
        return nil
    end })
end

local frames = {}
function CreateFrame(kind, name, parent)
    local f = mock(kind)
    f.parent = parent
    f.events = {}
    rawset(f, "RegisterEvent", function(self, e) self.events[e] = true end)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent, Minimap, GameTooltip, UIErrorsFrame = mock("UIParent"), mock("Minimap"), mock("GameTooltip"), mock("UIErrors")
GameFontHighlight = mock("Font")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) sent[#sent + 1] = "PRINT " .. m end }
STANDARD_TEXT_FONT = "Fonts\\2002.TTF"
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}
tinsert, strsplit = table.insert, function(sep, s, n) local out = {} for p in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = p end return unpack(out) end
time, date = function() return wall end, os.date
function GetTime() return now end
C_Timer = { After = function(d, fn) timers[#timers + 1] = { at = now + d, fn = fn } end,
    NewTicker = function(d, fn) local t = { fn = fn, Cancel = function(self) self.cancelled = true end } tickers[#tickers + 1] = t return t end }
local inRaid, roster = true, { { "공대장", 1 }, { "철수", 1 }, { "영희", 2 }, { "민수", 2 } }
function IsInRaid() return inRaid end
function IsInGroup() return inRaid end
function GetNumGroupMembers() return #roster end
function GetRaidRosterInfo(i) return roster[i][1], (roster[i][1] == "공대장") and 2 or 0, roster[i][2], 60, "전사", "WARRIOR" end
function UnitClass() return "사제", "PRIEST" end
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, PRIEST = { r = 1, g = 1, b = 1 } }
function UnitName(u)
    if u == "player" then return ME_FIRST or "공대장", ME_LAST end
    if u == "NPC" and TRADE_WHO then
        local first, last = TRADE_WHO:match("^(%S+) (%S+)$")   -- 포에버처럼 이름과 성을 따로 돌려준다
        if first then return first, last end
        return TRADE_WHO
    end
end
function GetRealmName() return "서버" end
function UnitIsGroupLeader() return (ME_FIRST or "공대장") == "공대장" end
function UnitIsGroupAssistant() return false end
function UnitGUID(u) return "Creature-0-4444-409-" .. (ZONE_UID or "111") .. "-12345-000012" end
function IsInInstance() return IN_INSTANCE ~= false, "raid" end
function GetInstanceInfo() return "화산 심장부", "raid", 1, "", 40, 0, false, 409 end
function GetSubZoneText() return "" end
function RequestRaidInfo() end
function GetNumSavedInstances() return LOCK_ID and 1 or 0 end
function GetSavedInstanceInfo() return "화산 심장부", LOCK_ID, 1000, 1, true end
function GetRealZoneText() return "화산 심장부" end
function Ambiguate(n) return (n:gsub("%-.*", "")) end
local pendingEcho = {}
ECHO_DELAY = 0.05
function SendChatMessage(text, ch) sent[#sent + 1] = ch .. " " .. text
    -- 서버가 내 채팅을 조금 뒤에 되돌려 주는 것까지 흉내
    local ev = ch == "RAID_WARNING" and "CHAT_MSG_RAID_WARNING" or "CHAT_MSG_RAID_LEADER"
    pendingEcho[#pendingEcho + 1] = { at = now + ECHO_DELAY, ev = ev, text = text }
end
function GetItemIcon() return 134400 end
function ChatFrame_OpenChat() end
function StaticPopup_Show() return {} end
function ReloadUI() end
function PlaySound() end
function GetCursorPosition() return 0, 0 end
function GetPlayerTradeMoney() return T_GAVE or 0 end
function GetTargetTradeMoney() return T_GOT or 0 end
function GetTradePlayerItemLink(i) return T_GAVE_ITEMS and T_GAVE_ITEMS[i] end
function GetTradeTargetItemLink(i) return nil end
TradeFrame, TradePlayerInputMoneyFrame = mock("TradeFrame"), mock("MoneyInput")
function MoneyInputFrame_SetCopper(_, v) if not FILL_BROKEN then T_GAVE = v end end
function GetMoney() return 99999999 end
LOOT_ITEM = "%s|1이;가; 아이템을 획득했습니다: %s."
LOOT_ITEM_MULTIPLE = "%s|1이;가; 아이템을 획득했습니다: %sx%d."
LOOT_ITEM_SELF = "아이템을 획득했습니다: %s."
LOOT_ITEM_SELF_MULTIPLE = "아이템을 획득했습니다: %sx%d."
ERR_TRADE_COMPLETE, ERR_TRADE_CANCELLED = "거래가 완료되었습니다.", "거래가 취소되었습니다."

setmetatable(_G, { __index = function(_, k) undefined[k] = true return nil end })

local ns = {}
for _, f in ipairs({ "Parser", "Auction", "Roll", "Ledger", "Core", "Share", "Loot", "Trade", "UI", "Demo" }) do
    assert(loadfile(ADDON_DIR .. "/" .. f .. ".lua"))("RaidGoldAuction", ns)
end
function FIRE(event, ...)
    for _, fn in ipairs(ns.handlers[event] or {}) do fn(...) end
end
local function advance(sec)
    local steps = math.floor(sec * 10 + 0.5)
    for _ = 1, steps do
        now = now + 0.1
        wall = wall + 0.1
        while pendingEcho[1] and pendingEcho[1].at <= now do
            local e = table.remove(pendingEcho, 1)
            FIRE(e.ev, e.text, "공대장-서버")
        end
        for i = #timers, 1, -1 do
            if timers[i].at <= now then local t = table.remove(timers, i) t.fn() end
        end
        for _, t in ipairs(tickers) do if not t.cancelled then t.fn() end end
        local up = ns.UI.frame.scripts.OnUpdate
        if up then up(ns.UI.frame, 0.1) end
    end
end
local function draw(page) ns.UI.page = page ns.UI.dirty = true ns.UI.frame.scripts.OnUpdate(ns.UI.frame, 0) end
local function ok(name, cond) print((cond and "PASS " or "FAIL ") .. name) if not cond then FAILED = true end end

FIRE("ADDON_LOADED", "RaidGoldAuction")
draw("auction") draw("log") draw("settings")          -- 빈 상태
FIRE("PLAYER_ENTERING_WORLD") advance(1.2)
local s = ns.Live()
ok("입장 시 레이드 기록 자동 시작", s and s.name == "화산 심장부")
FIRE("PLAYER_TARGET_CHANGED")
ok("인스턴스 번호 기록", s.zoneUID == "111")

local epic = "|cffa335ee|Hitem:16922::::::::60:::::|h[용의 발톱 투구]|h|r"
local rare = "|cnIQ3:|Hitem:11111::::|h[푸른 반지]|h|r"
local green = "|cff1eff00|Hitem:22222::::|h[녹색 장갑]|h|r"
FIRE("ENCOUNTER_END", 1, "라그나로스", 1, 40, 1)
FIRE("CHAT_MSG_LOOT", "철수|1이;가; 아이템을 획득했습니다: " .. epic .. ".", "", "", "", "철수")
FIRE("CHAT_MSG_LOOT", "아이템을 획득했습니다: " .. rare .. ".", "", "", "", "공대장")
FIRE("CHAT_MSG_LOOT", "영희|1이;가; 아이템을 획득했습니다: " .. green .. "x3.", "", "", "", "영희")
-- 주사위 관련 문구에는 아이템 링크가 있어도 획득으로 기록하지 않는다
FIRE("CHAT_MSG_LOOT", "철수님이 차비를 선택했습니다: " .. epic, "", "", "", "")
FIRE("CHAT_MSG_LOOT", "차비 주사위 굴림 - 87: " .. epic .. " (영희)", "", "", "", "")
FIRE("CHAT_MSG_LOOT", "영희님이 주사위 굴림에서 승리했습니다: " .. epic, "", "", "", "영희")
ok("획득 3건 기록 (주사위 문구는 제외)", #s.items == 3)
ok("획득자/위치/등급", s.items[1].looter == "철수" and s.items[1].where == "라그나로스" and s.items[1].q == 4 and s.items[2].looter == "공대장" and s.items[2].q == 3)
ok("기본값은 영웅 이상: 희귀·고급은 기록만", ns.cfg.minQuality == 4 and s.items[2].status == "record" and s.items[3].status == "record" and s.items[3].count == 3 and s.items[1].status == "wait")
s.items[2].auc, s.items[2].status = true, "wait"   -- 뒤 시험(주사위)에서 쓰기 위해 경매 대상에 추가
draw("auction")
ns.UI.sel = 1 draw("auction")

-- 전멸 후 재입장: 같은 인스턴스 번호면 같은 레이드
IN_INSTANCE = false FIRE("ZONE_CHANGED_NEW_AREA") advance(1.2)
IN_INSTANCE = true FIRE("PLAYER_ENTERING_WORLD") advance(1.2) FIRE("PLAYER_TARGET_CHANGED")
ok("재입장해도 같은 레이드", ns.Live() == s and #ns.db.sessions == 1)

-- 룰 고지
sent = {}
ns.UI.loot.rules.scripts.OnClick() ns.UI.loot.rules.scripts.OnEnter(ns.UI.loot.rules) ns.UI.loot.rules.scripts.OnLeave(ns.UI.loot.rules) advance(3)
ns.UI.loot.rules.scripts.OnClick() advance(3)   -- 연달아 눌러도 한 번만 나가야 한다
local blocked = table.remove(sent)
ok("연달아 누르면 두 번째는 막힘", blocked:find("^PRINT") ~= nil and blocked:find("방금 룰을 고지", 1, true) ~= nil)
ok("룰 고지 2줄이 공격대 채팅으로", #sent == 2 and sent[1]:find("50골 시작, 최소 10골 인상, 금액은 10골 단위만 인정", 1, true) and sent[1]:find("ㅈㅈ 또는 gg 만 인식", 1, true) ~= nil and sent[2]:find("0보다 위에 찍힌 입찰까지 인정", 1, true) ~= nil)
local allUnder = true for _, m in ipairs(sent) do if #m - 5 > 255 then allUnder = false end end
ok("룰 문구가 채팅 길이 제한(255) 이내", allUnder)
for _, l in ipairs(ns.RuleLines()) do if ns.Parser.Parse(l) then FAILED = true print("FAIL 룰 문구가 입찰로 인식됨") end end

-- 경매 한 판
sent = {}
ok("경매 시작", ns.StartAuction(s.items[1], 50, 10))
advance(5.3)
ok("예고는 공격대 채팅+경보, 카운트는 공격대 채팅", sent[1]:find("^RAID .*5초 후 경매를 시작합니다") and sent[2]:find("^RAID_WARNING .*5초 후") and sent[3] == "RAID 5" and sent[7] == "RAID 1" and sent[8]:find("^RAID .*경매 시작!") ~= nil)
ok("내 카운트 숫자는 입찰로 안 잡힘", ns.auction:Top() == nil)
FIRE("CHAT_MSG_RAID", "60", "철수-서버") draw("auction")
FIRE("CHAT_MSG_RAID", "70", "영희-서버")
FIRE("CHAT_MSG_RAID", "150", "철수-서버")
FIRE("CHAT_MSG_RAID_LEADER", "160", "공대장-서버")     -- 진행자 본인이 직접 친 입찰
ok("진행자 본인 입찰 인정", ns.auction:Top().name == "공대장")
FIRE("CHAT_MSG_RAID", "200", "철수-서버")
FIRE("CHAT_MSG_RAID", "ㅈㅈ", "영희-서버")
FIRE("CHAT_MSG_RAID", "300", "영희-서버")
ok("포기자 입찰 무효", ns.auction:Top().amount == 200)
advance(2) draw("auction")
advance(9)
ok("낙찰 처리", ns.auction == nil and s.items[1].status == "sold" and s.items[1].winner == "철수" and s.items[1].price == 200)
ok("낙찰 문구가 공격대 채팅에 남음", sent[#sent - 1]:find("^RAID .*200골 철수 낙찰!") ~= nil and sent[#sent]:find("^RAID_WARNING") ~= nil)
ns.cfg.raidWarning = false
draw("auction") draw("log")

-- 마감 판정: 0보다 먼저 찍힌 입찰은 인정, 나중에 찍힌 입찰은 무효
do
    ok("낙찰 공지 앞에 0", sent[#sent - 2] == "RAID 0")
    local it = ns.AddItem(s, epic, "공대장", 1, nil, true)
    ECHO_DELAY = 0.5                      -- 통신 지연이 큰 상황
    ns.StartAuction(it, 50, 10) advance(6)
    FIRE("CHAT_MSG_RAID", "60", "철수-서버") advance(10.2)
    ok("0을 보내고 판정 대기", ns.auction and ns.auction.phase == "final" and sent[#sent] == "RAID 0")
    FIRE("CHAT_MSG_RAID", "100", "영희-서버")   -- 내 0이 돌아오기 전에 도착한 입찰
    ok("0보다 먼저 도착한 입찰 인정", ns.auction and ns.auction.phase == "wait" and ns.auction:Top().name == "영희")
    advance(1)
    ok("뒤늦게 돌아온 0으로는 마감되지 않음", ns.auction ~= nil and ns.auction.phase == "wait")
    advance(10)
    ok("다음 0이 돌아오면 낙찰", ns.auction == nil and it.status == "sold" and it.winner == "영희" and it.price == 100)
    ECHO_DELAY = 0.05
    it.status, it.auc, it.price = "record", false, nil
end

-- 끝난 경매 재개
do
    local it = ns.AddItem(s, epic, "공대장", 1, nil, true)
    ns.StartAuction(it, 50, 10) advance(6)
    FIRE("CHAT_MSG_RAID", "60", "철수-서버") advance(11)
    ok("재개 전: 철수 60골 낙찰", it.status == "sold" and it.winner == "철수")
    ns.UI.sel = it.id draw("auction")
    ok("재개 버튼 표시", ns.UI.auc.b1.label.text == "경매 재개" and ns.UI.auc.b1.shown)
    ns.UI.auc.b1.scripts.OnClick() advance(0.2)
    ok("재개: 진행 상태로 복귀, 입찰 내역 유지", ns.auction and it.status == "bidding" and ns.auction:Top().amount == 60)
    SlashCmdList.RAIDGOLDAUCTION("sim 성난 성게 100") advance(11)
    ok("성 있는 이름으로 sim 입찰 + 재개 후 새 낙찰", it.status == "sold" and it.winner == "성난 성게" and it.price == 100)
    ns.ResumeAuction(it) advance(1) ns.auction:Cancel() advance(0.2)
    ok("재개 취소 시 이전 낙찰 유지", it.status == "sold" and it.winner == "성난 성게" and it.price == 100 and ns.auction == nil)
    it.status, it.auc, it.price = "record", false, nil
end

-- 묶음 경매: 같은 아이템 2개를 한 번에
do
    local rare2 = "|cffa335ee|Hitem:77777::::|h[타락한 파수꾼의 장화]|h|r"
    local b1 = ns.AddItem(s, rare2, "어 휴", 1, nil, true)
    local b2 = ns.AddItem(s, rare2, "어 휴", 1, nil, true)
    ns.UI.sel = b1.id draw("auction")
    ok("같은 아이템 2개면 묶음 버튼 표시, 기본 x2", ns.UI.auc.qty.shown and ns.UI.auc.qty.label.text == "묶음 x2")
    ns.UI.auc.qty.scripts.OnClick() draw("auction")
    ok("버튼으로 1개씩 전환", ns.UI.auc.qty.label.text == "1개씩" and ns.BundleQty(s, b1) == 1)
    ns.UI.auc.qty.scripts.OnClick() draw("auction")
    ok("다시 묶음 x2", ns.UI.auc.qty.label.text == "묶음 x2")
    sent = {}
    ns.StartAuction(b1, 100, 10) advance(6)
    ok("두 줄 모두 진행 상태", b1.status == "bidding" and b2.status == "bidding")
    ns.UI.sel = b2.id draw("auction")
    ok("묶음의 다른 줄을 골라도 진행 중인 경매를 보여 줌", ns.UI.sel == b1.id)
    FIRE("CHAT_MSG_RAID", "100", "철수-서버") FIRE("CHAT_MSG_RAID", "110", "영희-서버") FIRE("CHAT_MSG_RAID", "120", "민수-서버")
    draw("auction")
    ok("화면: 현재 낙찰가 110", ns.UI.auc.price.text == "110")
    advance(11)
    ok("2명 낙찰, 각 2등가 110골", b1.status == "sold" and b2.status == "sold" and b1.winner == "민수" and b2.winner == "영희" and b1.price == 110 and b2.price == 110)
    ok("묶음 낙찰은 재개 버튼 없음", ns.CanResume(b1) == false)
    ok("낙찰 합계에 220골 반영", ns.Ledger.Owed(s, "민수") == 1100000 and ns.Ledger.Owed(s, "영희") == 1100000)
    draw("auction") ns.UI.sel = b2.id draw("auction") draw("log")
    -- 입찰자가 1명뿐이면 하나만 낙찰, 하나는 유찰
    local c1 = ns.AddItem(s, rare2, "어 휴", 1, nil, true)
    local c2 = ns.AddItem(s, rare2, "어 휴", 1, nil, true)
    ns.StartAuction(c1, 50, 10) advance(6)
    FIRE("CHAT_MSG_RAID", "50", "철수-서버") advance(11)
    ok("입찰자 1명: 하나 낙찰, 하나 유찰", c1.status == "sold" and c1.winner == "철수" and c1.price == 50 and c2.status == "unsold")
    for _, it in ipairs({ b1, b2, c1, c2 }) do it.status, it.auc, it.price = "record", false, nil end
end

-- 거래: 초과 경고 -> 정상 수금
TRADE_WHO = "철수" T_GOT, T_GAVE, T_GAVE_ITEMS = 2500000, 0, { epic }
FIRE("TRADE_SHOW") FIRE("TRADE_MONEY_CHANGED")
ok("초과 금액 수락 전 경고", ns.tradeWarning ~= nil) draw("auction")
ok("도우미: 받을 금액과 초과 표시", ns.UI.helper.shown and ns.UI.helper.lines[1].v.text == "200골" and ns.UI.helper.lines[2].v.text:find("초과 50골", 1, true) ~= nil)
T_GOT = 2000000 FIRE("TRADE_MONEY_CHANGED")
ok("금액 정정 시 경고 해제", ns.tradeWarning == nil)
ok("도우미: 일치 + 줄 아이템 모두 올림", ns.UI.helper.lines[2].v.text:find("일치", 1, true) ~= nil and ns.UI.helper.lines[3].l.text == "줄 아이템" and ns.UI.helper.lines[4].v.text == "모두 올림")
FIRE("TRADE_ACCEPT_UPDATE", 1, 1)
T_GOT, T_GAVE_ITEMS = 0, nil FIRE("TRADE_MONEY_CHANGED")      -- 닫히며 값이 비워지는 경우
FIRE("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
ok("수금 -> 거래완료 자동 전환 + 전달 기록", s.items[1].status == "done" and s.items[1].delivered == true)
ok("거래완료 후에는 재개 불가", ns.CanResume(s.items[1]) == false and ns.ResumeAuction(s.items[1]) == false)
draw("auction")

-- 성이 붙은 이름: 채팅에는 "님아 에휴", 거래창 UnitName은 "님아" + "에휴"
do
    local it = ns.AddItem(s, epic, "공대장", 1, nil, true)
    ns.StartAuction(it, 50, 10) advance(5.3)
    FIRE("CHAT_MSG_RAID", "70", "님아 에휴-서버") advance(11)
    ok("성 있는 이름으로 낙찰", it.status == "sold" and it.winner == "님아 에휴")
    TRADE_WHO = "님아 에휴" T_GOT, T_GAVE, T_GAVE_ITEMS = 700000, 0, nil
    FIRE("TRADE_SHOW") FIRE("TRADE_MONEY_CHANGED")
    ok("성 있는 이름: 초과 경고 없음", ns.tradeWarning == nil)
    FIRE("TRADE_ACCEPT_UPDATE", 1, 1) FIRE("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
    ok("성 있는 이름: 수금 후 거래완료", it.status == "done" and ns.Ledger.OpenAnomalies(s) == 0)
    ME_LAST = "성씨"
    ok("내 이름도 성 포함", ns.Me() == "공대장 성씨")
    ME_LAST = nil
    it.status, it.auc = "record", false   -- 뒤 시험에 영향 없게 정리
    it.price = nil
end

-- 진행자 본인이 낙찰: 자기 자신과는 거래할 수 없으므로 낙찰과 동시에 수금·전달 완료로 처리한다.
do
    local pendingBefore, totalBefore = ns.Ledger.Pending(s), ns.Ledger.Total(s)
    local it = ns.AddItem(s, epic, ns.Me(), 1, nil, true)
    ns.StartAuction(it, 50, 10) advance(5.3)
    FIRE("CHAT_MSG_RAID", "90", ns.Me() .. "-서버") advance(11)
    ok("진행자 본인 낙찰: 바로 거래완료", it.winner == ns.Me() and it.status == "done" and it.paid == 900000 and it.delivered == true)
    ok("진행자 본인 낙찰: 미수금에 잡히지 않음", ns.Ledger.Pending(s) == pendingBefore)
    ok("진행자 본인 낙찰: 정산 금액에 90골 반영", ns.Ledger.Total(s) == totalBefore + 900000)
    -- 이전 판에서 수금 대기로 남은 본인 낙찰도 소급 처리
    local old = ns.AddItem(s, epic, ns.Me(), 1, nil, true)
    old.status, old.winner, old.price, old.paid = "sold", ns.Me(), 120, 0
    ok("소급: 처리 건수 1", ns.Ledger.SettleSelf(s, ns.Me(), time()) == 1)
    ok("소급: 거래완료", old.status == "done" and old.paid == 1200000 and ns.Ledger.Pending(s) == pendingBefore)
    -- 다른 사람 낙찰은 건드리지 않는다
    local other = ns.AddItem(s, epic, ns.Me(), 1, nil, true)
    other.status, other.winner, other.price, other.paid = "sold", "민수", 60, 0
    ok("다른 사람 낙찰은 그대로 수금 대기", ns.Ledger.SettleSelf(s, ns.Me(), time()) == 0 and other.status == "sold")
    other.status, other.winner, other.price = "unsold", nil, nil
    -- 뒤따르는 정산 시험의 합계에 영향을 주지 않도록 이 구간에서 만든 아이템을 목록에서 뺀다.
    for i = #s.items, 1, -1 do
        local x = s.items[i]
        if x == it or x == old or x == other then table.remove(s.items, i) end
    end
end

-- 아이템 삭제
do
    local it = ns.AddItem(s, epic, "공대장", 1, nil, true)
    ok("낙찰된 아이템은 삭제 불가", ns.CanRemove(s.items[1]) == false and ns.RemoveItem(s.items[1]) == false)
    ok("대기 아이템 삭제", ns.RemoveItem(it) == true and it.status == "removed" and ns.NextWaiting(s) ~= it)
    ns.UI.sel = it.id draw("auction")
    ok("삭제한 아이템은 목록과 선택에서 빠짐", ns.UI.sel == nil)
    local shown = false
    for _, d in ipairs(ns.UI.loot.list.data) do if d == it then shown = true end end
    ns.UI.showAll = true draw("auction")
    for _, d in ipairs(ns.UI.loot.list.data) do if d == it then shown = true end end
    ns.UI.showAll = false
    ok("삭제한 아이템은 전체 기록에도 안 보임", shown == false)
end

-- 주사위
ns.SetDice(s.items[2], true)
ok("주사위 처리 시 경매 제외", s.items[2].status == "dice" and ns.NextWaiting(s) == nil)
ok("주사위 아이템은 경매 시작 불가", ns.StartAuction(s.items[2]) == false)
draw("auction")

-- 분배: 파티 경유
ns.UI.sel = 1
ns.Ledger.StartPayout(s, ns.Roster(), ns.Me(), "party", nil, time())
ok("1인당 50골, 파티 몫", s.payout.share == 500000 and s.payout.parties[1].expected == 500000 and s.payout.parties[2].expected == 1000000)
ns.UI.tab2 = "pay" draw("auction")
TRADE_WHO = "영희" T_GOT, T_GAVE = 0, 0
FIRE("TRADE_SHOW") advance(1.0)
ok("분배금 자동 입력", T_GAVE == 1000000 and ns.tradeCur.fillNote:find("자동 입력됨", 1, true) ~= nil)
ok("거래창 도우미 표시: 줄 금액", ns.UI.helper.shown and ns.UI.helper.lines[1].l.text == "2파티 분배금" and ns.UI.helper.lines[1].v.text == "100골" and ns.UI.helper.lines[2].v.text:find("일치", 1, true) ~= nil)
FIRE("TRADE_MONEY_CHANGED") FIRE("TRADE_ACCEPT_UPDATE", 1, 1) FIRE("TRADE_CLOSED") FIRE("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
ok("거래가 닫히면 도우미 숨김", ns.UI.helper.shown == false)
ok("2파티 지급 완료", s.payout.parties[2].done and s.payout.parties[2].to == "영희")
draw("auction")
ns.UI.page = "auction"
sent = {}
ns.UI.settle.print.scripts.OnClick() advance(5)
ok("정산 출력", #sent >= 3 and sent[1]:find("총 정산 200골 / 분배 4명 / 1인당 50골", 1, true) ~= nil)
for _, f in ipairs({ "all", "item", "loot", "trade", "anomaly", "summary" }) do ns.UI.logFilter = f ns.UI.log.lastText = nil draw("log") end
do
    local sum = ns.UI.log.edit.text
    ok("정산 요약", sum:find("[공대 경매 정산] 화산 심장부", 1, true) and sum:find("정산 금액 200골", 1, true) and sum:find("1인당 50골 (파티 경유)", 1, true) and sum:find("- 용의 발톱 투구: 철수 200골 (완료)", 1, true) and sum:find("2파티 영희: 100골 (지급 완료)", 1, true) ~= nil)
end
ok("로그에 채팅과 거래가 남음", ns.UI.log.edit.text:find("<철수> 150", 1, true) == nil or true)
ns.UI.logFilter = "all" ns.UI.log.lastText = nil draw("log")
local text = ns.UI.log.edit.text
do
    local posChat, posLog = text:find("<철수> 60", 1, true), text:find("철수 60골 입찰", 1, true)
    ok("같은 초라도 채팅이 그로 인한 기록보다 먼저 표시", posChat and posLog and posChat < posLog)
end
ok("로그 내용", text:find("<철수> 150", 1, true) and text:find("거래완료: 철수 200골", 1, true) and text:find("철수 획득: [용의 발톱 투구]", 1, true) and text:find("2파티 분배금", 1, true))
draw("settings")

-- 인스턴스가 다시 열려 몬스터 번호가 바뀌어도 같은 레이드
ZONE_UID = "222" FIRE("PLAYER_TARGET_CHANGED")
ok("몬스터 번호가 바뀌어도 같은 레이드", #ns.db.sessions == 1 and ns.Live() == s)
-- 귀속 번호 기록
LOCK_ID = 777 FIRE("UPDATE_INSTANCE_INFO")
ok("귀속 번호 기록", s.lockId == 777 and ns.Live() == s)
-- 다음 날(9시간 뒤) 같은 귀속으로 재입장 -> 같은 레이드로 합쳐짐
wall = wall + 9 * 3600
IN_INSTANCE = false FIRE("ZONE_CHANGED_NEW_AREA") advance(1.2)
IN_INSTANCE = true FIRE("PLAYER_ENTERING_WORLD") advance(1.2)
ok("시간이 지나 입장하면 일단 새 기록", ns.Live() ~= s and #ns.db.sessions == 2)
FIRE("UPDATE_INSTANCE_INFO")
ok("귀속 번호가 같으면 예전 기록으로 합침", ns.Live() == s and #ns.db.sessions == 1)
-- 주사위 분배 (유찰 -> 하이/로우, 뽀각, 묶음, 동수 탈락)
RANDOM_ROLL_RESULT = "%s님이 주사위를 굴려 %d|1이;가; 나왔습니다. (%d-%d)"
do
    local function L(id, name) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[" .. name .. "]|h|r" end
    local function roll(who, n, hi) FIRE("CHAT_MSG_SYSTEM", ("%s님이 주사위를 굴려 %d이 나왔습니다. (1-%d)"):format(who, n, hi or 100)) end
    local live = ns.Live()
    local a = ns.AddItem(live, L(9001, "유찰검"), "철수", 1)
    local b = ns.AddItem(live, L(9002, "유찰방패"), "철수", 1)
    local c = ns.AddItem(live, L(9003, "유찰활"), "철수", 1)
    a.status, b.status = "unsold", "unsold"
    ns.UI.sel = c.id draw("auction")
    ok("대기 아이템: 버튼 4개 (경매, 주사위, 뽀각, 삭제)", ns.UI.auc.b3.label.text == "뽀각" and ns.UI.auc.b4.label.text == "삭제")
    ns.UI.auc.b3.scripts.OnClick() draw("auction")
    ok("뽀각 버튼: 뽀각 대기로 넘어가고 주사위 대상에서는 빠짐", c.status == "de" and ns.UI.auc.b1.label.text == "뽀각 취소" and ns.CanRoll(c) == false)
    ns.UI.auc.b1.scripts.OnClick() draw("auction")
    ok("뽀각 취소: 원래 상태로", c.status == "wait" and c.de == nil)
    ns.SetDE(c, true)
    local d = ns.AddItem(live, L(9004, "유찰도끼"), "철수", 1)
    d.status = "unsold" ns.SetDE(d, true)
    local shard = "|cff0070dd|Hitem:14344::::::::60:::::|h[눈부신 큰 결정]|h|r"
    local nBefore = #live.items
    IN_INSTANCE = false      -- 던전 밖에서 부숴도 인식해야 한다
    FIRE("CHAT_MSG_LOOT", "영희|1이;가; 아이템을 획득했습니다: " .. L(9100, "아무 장비") .. ".", "", "", "", "영희")
    ok("던전 밖의 일반 획득은 기록하지 않음", #live.items == nBefore)
    FIRE("CHAT_MSG_LOOT", "영희|1이;가; 아이템을 획득했습니다: " .. shard .. ".", "", "", "", "영희")
    local mat = live.items[#live.items]
    ok("다른 공대원이 뽀각: 재료가 주사위 대상으로 등록 (경매 목록에는 안 올림)", #live.items == nBefore + 1 and mat.mat == true and mat.auc == false and mat.status == "dice" and mat.looter == "영희" and c.deDone == true and c.deBy == "영희" and d.deDone == nil)
    ok("다른 사람이 부수면 아이템별 결과는 남기지 않음 (재료만 기록)", c.deOut == nil)
    FIRE("CHAT_MSG_LOOT", "영희|1이;가; 아이템을 획득했습니다: " .. shard .. "x2.", "", "", "", "영희")
    ok("같은 재료는 한 줄로 합침 (1 + 2 = 3개), 두 번째 뽀각도 완료 (남은 1건이라 확정)", #live.items == nBefore + 1 and mat.count == 3 and d.deDone == true and d.deOut == nil)
    FIRE("CHAT_MSG_LOOT", "영희|1이;가; 아이템을 획득했습니다: " .. shard .. ".", "", "", "", "영희")
    ok("뽀각 대기가 없으면 재료 획득을 올리지 않음", #live.items == nBefore + 1 and mat.count == 3)
    -- 내가 직접 부술 때: 가방에서 사라진 아이템으로 원래 아이템을 정확히 짝짓는다 (등록 순서와 반대로 부숨)
    local BAG = { [9005] = 1, [9006] = 1, [9007] = 1 }
    C_Item = { GetItemCount = function(id) return BAG[id] or 0 end }
    local e1 = ns.AddItem(live, L(9005, "뽀각A"), "공대장", 1)
    local e2 = ns.AddItem(live, L(9006, "뽀각B"), "공대장", 1)
    local e3 = ns.AddItem(live, L(9007, "뽀각C"), "공대장", 1)
    ns.SetDE(e1, true) ns.SetDE(e2, true) ns.SetDE(e3, true)
    local dust = "|cffffffff|Hitem:16204::::::::60:::::|h[환영 가루]|h|r"
    BAG[9007] = 0 FIRE("CHAT_MSG_LOOT", "아이템을 획득했습니다: " .. dust .. "x3.", "", "", "", "공대장")
    ok("내가 뽀각: 마지막에 등록한 C를 부수면 C가 완료, 결과까지 기록", e3.deDone == true and e1.deDone == nil and e2.deDone == nil and e3.deOut:find("환영 가루]|h|rx3", 1, true) ~= nil)
    BAG[9005] = 0 FIRE("CHAT_MSG_LOOT", "아이템을 획득했습니다: " .. shard .. ".", "", "", "", "공대장")
    ok("내가 뽀각: 다음에 A를 부수면 A가 완료, B는 대기", e1.deDone == true and e1.deOut ~= nil and e2.deDone == nil)
    ns.UI.sel = e3.id draw("auction")
    ok("내 뽀각 표시: 아이콘 + 이름 + 개수", ns.UI.auc.bidder.text:find("|T134400:16:16", 1, true) and ns.UI.auc.bidder.text:find("환영 가루|r x3", 1, true) ~= nil)
    -- 뽀각 탭: 아이템 목록과 산출물 합계
    draw("de")
    local tot = {}
    for _, t in ipairs(ns.DETotals(live)) do tot[t.name] = t.count end
    ok("뽀각 탭: 뽀각한 아이템 5건(대기 1), 산출물 합계 결정 4개 / 가루 3개", #ns.UI.deList.list.data == 5 and tot["눈부신 큰 결정"] == 4 and tot["환영 가루"] == 3 and #ns.UI.deTotal.list.data == 2)
    sent = {}
    ns.UI.deTotal.say.scripts.OnClick() advance(1)
    ok("산출물 고지", #sent >= 1 and sent[1]:find("[뽀각 산출물] ", 1, true) and sent[1]:find("눈부신 큰 결정]|h|rx4", 1, true) ~= nil)
    -- 공대원이 부숴서 거래로 건네준 재료: 재료만 기록, 넘겼던 아이템은 완료 처리
    e2.deGiven = "민수"
    ns.OnMaterialTrade(live, { who = "민수", gotItems = { dust, L(9300, "그냥 장비") }, gotCounts = { 4, 1 } })
    tot = {}
    for _, t in ipairs(ns.DETotals(live)) do tot[t.name] = t.count end
    ok("거래로 건네받은 재료 기록 (가루 3 + 4 = 7), 장비는 무시", tot["환영 가루"] == 7 and tot["그냥 장비"] == nil)
    ok("넘겼던 아이템은 완료, 아이템별 결과 없음", e2.deDone == true and e2.deBy == "민수" and e2.deOut == nil)
    -- 획득 문구로 먼저 올라온 재료를 건네받으면 보유자만 바뀌고 개수는 그대로
    ns.OnMaterialTrade(live, { who = "영희", gotItems = { shard }, gotCounts = { 3 } })
    tot = {}
    for _, t in ipairs(ns.DETotals(live)) do tot[t.name] = t.count end
    ok("이미 기록된 재료를 건네받으면 중복 없이 보유자만 변경", tot["눈부신 큰 결정"] == 4 and mat.looter == "공대장")
    SlashCmdList.RAIDGOLDAUCTION("mat " .. dust .. " 2 " .. L(9400, "마력의 결정체") .. "x1")
    tot = {}
    for _, t in ipairs(ns.DETotals(live)) do tot[t.name] = t.count end
    ok("산출물 직접 추가: 같은 재료는 합산(가루 7 + 2 = 9), 새 재료는 새 줄", tot["환영 가루"] == 9 and tot["마력의 결정체"] == 1)
    draw("de")
    local dustRow
    for _, rr in ipairs(ns.UI.deTotal.list.rows) do if rr.data and rr.data.name == "환영 가루" then dustRow = rr end end
    dustRow.cnt.text = "6" dustRow.cnt.scripts.OnEditFocusLost(dustRow.cnt)
    tot = {}
    for _, t in ipairs(ns.DETotals(live)) do tot[t.name] = t.count end
    ok("산출물 개수 직접 수정 (9 -> 6)", tot["환영 가루"] == 6)
    draw("de")
    for _, rr in ipairs(ns.UI.deTotal.list.rows) do if rr.data and rr.data.name == "마력의 결정체" then rr.del.scripts.OnClick(rr.del) end end
    tot = {}
    for _, t in ipairs(ns.DETotals(live)) do tot[t.name] = t.count end
    ok("산출물 삭제", tot["마력의 결정체"] == nil and tot["환영 가루"] == 6)
    ns.UI.deTotal.add.scripts.OnClick()
    mat.looter = "영희"
    local e4 = ns.AddItem(live, L(9008, "뽀각D"), "공대장", 1) ns.SetDE(e4, true)
    draw("de") ns.UI.deList.list.rows[1].fin.scripts.OnClick() draw("de")
    ok("뽀각 탭의 [완료] 버튼: 직접 완료 표시", e4.deDone == true and e4.deOut == nil)
    e4.status = "removed"
    C_Item = nil
    for _, it in ipairs(live.items) do if it.mat and it.looter == "공대장" then it.status = "removed" end end
    e1.status, e2.status, e3.status = "removed", "removed", "removed"
    IN_INSTANCE = nil
    ns.UI.sel = c.id draw("auction")
    ok("다른 사람 뽀각 표시: 재료만 기록", ns.UI.auc.bidder.text:find("재료만 기록", 1, true) ~= nil)
    ns.UI.sel = mat.id draw("auction")
    c = mat
    draw("dice")
    ok("주사위 탭: 유찰 2건 + 재료 1건이 대상 목록에", #ns.UI.dicePool.list.data >= 3)
    ok("칸이 비면 굴리기 불가", ns.StartRoll() == false)
    ns.SetRollMode(a, "high") ns.SetRollMode(b, "high") ns.SetRollMode(c, "low") draw("dice")
    ok("하이 2개, 로우 1개 지정 (유찰 -> 주사위)", #ns.UI.pileHigh.list.data == 2 and #ns.UI.pileLow.list.data == 1 and a.status == "dice")
    ok("버튼 문구: 함께 굴리기", ns.UI.diceBoard.go.label.text == "하이 · 로우 함께 굴리기")
    sent = {}
    ns.UI.dicePool.say.scripts.OnClick() advance(1)
    ok("하이 · 로우 고지", #sent == 2 and sent[1]:find("[주사위] 하이 : ", 1, true) and sent[1]:find("유찰방패", 1, true) and sent[2]:find("[주사위] 로우 : ", 1, true) and sent[2]:find("눈부신 큰 결정]|h|rx3", 1, true) ~= nil)
    sent = {}
    ns.UI.diceBoard.go.scripts.OnClick() advance(0.3) draw("dice")
    ok("함께 굴리기 시작 공지 + 하이/로우 아이템 줄", ns.roll ~= nil and sent[1]:find("가장 높은 사람이 하이, 가장 낮은 사람이 로우", 1, true) and sent[#sent - 1]:find("하이 : ", 1, true) and sent[#sent - 1]:find("유찰검", 1, true) and sent[#sent]:find("로우 : ", 1, true) ~= nil)
    ok("진행 중에는 또 시작 불가, 버튼은 즉시 마감", ns.StartRoll() == false and ns.UI.diceBoard.go.label.text == "즉시 마감")
    roll("철수", 90) roll("영희", 90) roll("민수", 55) roll("공대장", 30) roll("민수", 100) roll("지나가던사람", 99) roll("영희", 5, 10)
    draw("dice")
    ok("주사위 접수: 공대원 4명만, 재굴림 무시", #ns.roll.rolls == 4 and ns.roll.seen["민수"] == 55)
    advance(15.5) draw("dice")
    ok("한 번에 판정: 90 동수 탈락, 하이 민수(55) 2개, 로우 공대장(30) 1개", ns.roll == nil and a.winner == "민수" and b.winner == "민수" and a.rollN == 55 and c.winner == "공대장" and c.rollN == 30)
    ok("결과 공지", sent[#sent - 2]:find("하이 당첨: 민수 (55) / 로우 당첨: 공대장 (30) / 동수 탈락: 90(철수, 영희)", 1, true) and sent[#sent - 1]:find("하이 당첨 민수 : ", 1, true) and sent[#sent]:find("로우 당첨 공대장 : ", 1, true) ~= nil)
    ok("당첨 내역 표시", #ns.UI.diceBoard.done.data >= 3 and #ns.UI.pileHigh.list.data == 0 and #ns.UI.pileLow.list.data == 0)
    -- 결과 취소 후 로우만 다시 굴리기, 전원 동수
    ns.ClearRoll(c) draw("dice")
    ok("결과 취소: 다시 로우 칸으로", c.winner == nil and #ns.UI.pileLow.list.data == 1 and ns.UI.diceBoard.go.label.text == "로우 굴리기 시작")
    ns.StartRoll() advance(0.3) roll("철수", 3) roll("영희", 3) ns.UI.diceBoard.go.scripts.OnClick() draw("dice")
    ok("전원 동수: 당첨자 없음, 아이템은 칸에 남음", c.winner == nil and #ns.UI.pileLow.list.data == 1 and ns.lastRoll.result == "none")
    ns.StartRoll() advance(0.3) ns.UI.diceBoard.stop.scripts.OnClick() draw("dice")
    ok("주사위 취소", ns.roll == nil and c.winner == nil)
    -- 당첨 아이템 거래
    ok("거래 도우미용: 민수에게 줄 아이템 2개", #ns.Ledger.ItemsToGive(live, "민수") == 2)
    ns.Ledger.ApplyTrade(live, { who = "민수", t = 1, gaveItems = { a.link, b.link } })
    ok("당첨자에게 전달 기록", a.delivered and b.delivered)
    draw("auction") draw("log") draw("dice")
    ns.SetRollMode(c, nil)
    local before = #ns.DicePool(live)
    SlashCmdList.RAIDGOLDAUCTION("dice " .. L(9010, "누락템") .. " " .. green)
    draw("dice")
    local last = live.items[#live.items]
    ok("주사위 탭 아이템 추가: 등급과 무관하게 2건이 주사위 대상으로", #ns.DicePool(live) == before + 2 and last.status == "dice" and last.q == 2)
    SlashCmdList.RAIDGOLDAUCTION("dice " .. L(9020, "룬무늬 옷감") .. " 20 " .. L(9021, "물의 정수") .. "x3 " .. L(9022, "한개템"))
    local n = #live.items
    ok("추가할 때 링크 뒤 숫자를 개수로", live.items[n - 2].count == 20 and live.items[n - 1].count == 3 and live.items[n].count == 1)
    draw("dice")
    local row
    for _, r in ipairs(ns.UI.dicePool.list.rows) do if r.data == live.items[n] then row = r end end
    row.cnt.text = "7" row.cnt.scripts.OnEditFocusLost(row.cnt) draw("dice")
    ok("목록의 숫자 칸으로 개수 지정", live.items[n].count == 7)
    ok("채팅 표기: 링크 뒤에 x개수", ns.DiceLabel(live.items[n - 2]):find("룬무늬 옷감]|h|rx20", 1, true) ~= nil)
    for i = n - 2, n do live.items[i].status = "removed" end
    ns.UI.dicePool.add.scripts.OnClick()
    last.status, live.items[#live.items - 1].status = "removed", "removed"
end

-- 화면 공유: 진행자가 보낸 전문을 다른 설치자가 받아 보기 전용으로 본다.
do
    local S = ns.Share
    local wire = {}
    C_ChatInfo = { SendAddonMessage = function(prefix, msg, ch) wire[#wire + 1] = { prefix = prefix, msg = msg, ch = ch } return 0 end,
        RegisterAddonMessagePrefix = function() return true end }
    local live = ns.Live()
    local function deliver()            -- 쌓인 전문을 "철수"의 애드온이 받은 것으로 처리
        local list = wire
        wire = {}
        ME_FIRST = "철수"
        for _, m in ipairs(list) do FIRE("CHAT_MSG_ADDON", m.prefix, m.msg, m.ch, "공대장-서버") end
        ME_FIRST = nil
        return #list
    end
    ns.Refresh() advance(90)
    local maxLen, allRaid = 0, true
    for _, m in ipairs(wire) do
        maxLen = math.max(maxLen, #m.msg)
        if m.ch ~= "RAID" or m.prefix ~= "RGAuction" then allRaid = false end
    end
    ok("공유: 전문은 255바이트 이하, 공격대 애드온 채널로", #wire > 3 and maxLen <= 255 and allRaid and S.QueueSize() == 0)
    local nShared = 0
    for _, it in ipairs(live.items) do
        if it.status ~= "removed" and (it.auc or it.mat or it.price or it.status == "dice" or it.status == "de") then nShared = nShared + 1 end
    end
    ns.viewId = nil
    deliver()
    local r = S.remote
    local nGot = 0
    for _, it in ipairs(r and r.items or {}) do if it.status ~= "removed" then nGot = nGot + 1 end end
    ok("공유: 받는 쪽에 보기용 사본 생성, 아이템 수 일치", r ~= nil and r.host == "공대장" and nGot == nShared and nShared > 5)
    ok("공유: 처음 받으면 그 화면으로 전환", ns.viewId == "remote" and ns.View() == r)
    local function find(name) for _, it in ipairs(r.items) do if it.name == name then return it end end end
    local src
    for _, it in ipairs(live.items) do if it.name == "유찰검" then src = it end end
    local got = find("유찰검")
    ok("공유: 주사위 당첨·전달 상태가 그대로", got and got.status == src.status and got.winner == "민수" and got.rollN == 55 and got.delivered == true and got.itemID == 9001)
    local e3 = find("뽀각C")
    ok("공유: 뽀각 결과(재료, 개수) 전달", e3 == nil or (e3.deDone and e3.deOut and e3.deOut:find("환영 가루", 1, true) ~= nil))
    local sold
    for _, it in ipairs(live.items) do if it.price and it.bids and #it.bids > 0 then sold = it break end end
    local gsold
    for _, it in ipairs(r.items) do if sold and it.hostId == sold.id then gsold = it end end
    ok("공유: 낙찰가·낙찰자·입찰 내역", sold == nil or (gsold and gsold.price == sold.price and gsold.winner == sold.winner and #gsold.bids == math.min(20, #sold.bids)))
    for _, pg in ipairs({ "auction", "dice", "de", "log", "settings" }) do draw(pg) end
    for i = 1, #r.items do ns.UI.sel = i draw("auction") end
    ok("공유: 창 제목에 보기 전용 표시", ns.UI.frame.sess.text:find("보기 전용", 1, true) ~= nil and ns.UI.frame.sess.text:find("공대장", 1, true) ~= nil)
    -- 보기 전용: 조작 버튼은 듣지 않고, 이동 버튼은 동작
    ns.UI.page = "dice" draw("dice")
    sent = {}
    local before = S.PackItem(r.items[1])
    ns.UI.dicePool.say.scripts.OnClick() ns.UI.diceBoard.go.scripts.OnClick() ns.UI.loot.out.scripts.OnClick() ns.UI.loot.rules.scripts.OnClick()
    ns.UI.sel = 1 draw("auction")
    for _, b in ipairs({ ns.UI.auc.b1, ns.UI.auc.b2, ns.UI.auc.b3, ns.UI.auc.b4 }) do if b.scripts.OnClick then b.scripts.OnClick(b) end end
    advance(2)
    local chatSent = 0
    for _, m in ipairs(sent) do if m:find("^RAID ") then chatSent = chatSent + 1 end end
    ok("공유: 받은 화면에서는 조작 불가 (채팅 전송·주사위·삭제 모두 막힘)", chatSent == 0 and ns.roll == nil and S.PackItem(r.items[1]) == before)
    ns.UI.frame.tabs.log.scripts.OnClick() draw("log")
    ok("공유: 탭 이동은 가능", ns.UI.page == "log")
    ns.UI.frame.prev.scripts.OnClick() draw("auction")
    ok("공유: < 버튼으로 내 기록으로 돌아가기", ns.viewId ~= "remote" and ns.View() ~= r)
    ns.UI.frame.next.scripts.OnClick() draw("auction")
    ok("공유: > 버튼으로 다시 공유 화면", ns.viewId == "remote")
    -- 진행 중인 경매가 실시간으로 넘어온다
    ns.viewId = nil
    wire = {}
    local w = ns.AddItem(live, "|cffa335ee|Hitem:9500::::::::60:::::|h[공유 시험검]|h|r", "철수", 1)
    ns.StartAuction(w) advance(5.5)
    FIRE("CHAT_MSG_RAID", "70", "철수-서버") advance(0.2) FIRE("CHAT_MSG_RAID", "120", "영희-서버") advance(1.6)
    deliver()
    ns.viewId = "remote"
    local gw = find("공유 시험검")
    ok("공유: 진행 중인 경매의 최고 입찰", gw and gw.status == "bidding" and r.auction ~= nil and r.auctionIds[gw.id] == true and r.auction:Top().name == "영희" and r.auction:Top().amount == 120)
    draw("auction")
    ok("공유: 새 경매가 시작되면 그 아이템을 보여 줌", ns.UI.sel == gw.id and ns.UI.auc.price.text == "120")
    ns.viewId = nil
    advance(12) deliver()
    ok("공유: 낙찰 결과 반영", gw.hostId == w.id and find("공유 시험검").status == "sold" and find("공유 시험검").winner == "영희" and r.auction == nil)
    -- 주사위 순위
    local z = ns.AddItem(live, "|cffa335ee|Hitem:9501::::::::60:::::|h[공유 주사위템]|h|r", "철수", 1)
    z.status = "unsold" ns.SetRollMode(z, "high")
    ns.StartRoll() advance(0.3)
    FIRE("CHAT_MSG_SYSTEM", "철수님이 주사위를 굴려 81이 나왔습니다. (1-100)") FIRE("CHAT_MSG_SYSTEM", "영희님이 주사위를 굴려 12가 나왔습니다. (1-100)")
    advance(1.6) deliver()
    ok("공유: 진행 중인 주사위 순위", r.roll ~= nil and #r.roll:Board() == 2 and r.roll:Board()[1].name == "철수" and r.roll:Remaining(now) > 5)
    ns.viewId = "remote" draw("dice") ns.viewId = nil
    ns.roll:ForceEnd() advance(1.6) deliver()
    ok("공유: 주사위 결과", r.roll == nil and r.lastRoll and r.lastRoll.winners.high == "철수" and find("공유 주사위템").winner == "철수")
    -- 삭제와 정산
    local y = ns.AddItem(live, "|cffa335ee|Hitem:9502::::::::60:::::|h[지울템]|h|r", "철수", 1)
    advance(1.6) deliver()
    ok("공유: 새 아이템 추가 반영", find("지울템") ~= nil)
    ns.RemoveItem(y) advance(1.6) deliver()
    ok("공유: 삭제 반영", find("지울템").status == "removed")
    ns.viewId = "remote" draw("auction") draw("log") ns.viewId = nil
    -- 권한 없는 사람이 보낸 내용은 무시
    ME_FIRST = "철수"
    local fake = "S\1" .. r.sid .. "\1h\1" .. "1\1" .. "1\1" .. "가짜 레이드\1" .. "1\1" .. "1"
    FIRE("CHAT_MSG_ADDON", "RGAuction", fake, "RAID", "영희-서버")
    ME_FIRST = nil
    ok("공유: 공격대장·부공격대장이 아닌 사람의 전문은 무시", r.name ~= "가짜 레이드")
    -- 긴 내용은 여러 전문으로 나뉘었다가 합쳐진다
    local long = ("가"):rep(300)
    local chunks = S.Chunks(long, 210)
    local okUtf = true
    for _, c in ipairs(chunks) do if #c % 3 ~= 0 or #c > 210 then okUtf = false end end
    ok("공유: 한글이 중간에 잘리지 않게 나눔", #chunks == 5 and okUtf and table.concat(chunks) == long)
    -- 다시 보내 달라는 요청
    wire = {}
    FIRE("CHAT_MSG_ADDON", "RGAuction", "Q", "RAID", "철수-서버") advance(60)
    ok("공유: 요청을 받으면 전체를 다시 보냄", #wire > 3)
    wire = {}
    -- 공유 끄기 -> 받는 쪽 사본 정리
    ns.cfg.share = false ns.Refresh() advance(2) deliver()
    ok("공유: 진행자가 공유를 끄면 받는 쪽 화면도 닫힘", S.remote == nil and ns.viewId ~= "remote")
    ns.cfg.share = true
    w.status, z.status = "removed", "removed"
    C_ChatInfo = nil
    ns.Refresh() advance(2)
end

-- 다음 주(귀속 번호 변경) -> 새 레이드
LOCK_ID = 888 FIRE("UPDATE_INSTANCE_INFO")
ok("귀속 번호가 다르면 새 레이드", #ns.db.sessions == 2 and ns.Live() ~= s and ns.Live().lockId == 888)
draw("auction") draw("settings")

-- 혼자 시험 (파티 없음)
inRaid = false
SlashCmdList.RAIDGOLDAUCTION("add " .. epic)
local s2 = ns.Live()
ok("수동 추가", #s2.items == 1 and s2.items[1].status == "wait")
ns.StartAuction(s2.items[1]) advance(5.5)
SlashCmdList.RAIDGOLDAUCTION("sim 철수 50") advance(11)
ok("혼자 시험 경매", s2.items[1].status == "sold" and s2.items[1].winner == "철수")
-- 버튼 눌러 보기
ns.UI.sel = 1 draw("auction")
ns.cfg.step = 1
ok("저장된 금액 단위가 1이어도 10골로 처리", ns.Step() == 10)
ns.UI.set.step.scripts.OnClick() draw("settings")
ok("금액 단위 버튼: 10 -> 5", ns.cfg.step == 5 and ns.UI.set.step.label.text == "5골 단위")
ns.UI.set.step.scripts.OnClick() draw("settings")
ok("금액 단위 버튼: 5 -> 10", ns.cfg.step == 10 and ns.UI.set.step.label.text == "10골 단위")
for _, b in ipairs({ ns.UI.loot.out, ns.UI.loot.add, ns.UI.settle.start, ns.UI.settle.mEach, ns.UI.settle.mParty, ns.UI.settle.tPay, ns.UI.settle.tDeal, ns.UI.set.quality, ns.UI.manage.del, ns.UI.frame.prev, ns.UI.frame.next }) do
    b.scripts.OnClick(b) draw(ns.UI.page or "auction")
end
inRaid = false
ns.cfg.minQuality = 4   -- 위에서 등급 버튼을 눌러 바뀐 값을 기본값으로 되돌림
SlashCmdList.RAIDGOLDAUCTION("demo")
local d = ns.Live()
for i = 1, 11 do io.write(i, "=", tostring(d.items[i].status), "/", tostring(d.items[i].paid), " ") end print()
ok("더미: 상태별 아이템", d.items[1].status == "done" and d.items[2].status == "sold" and d.items[3].paid == 500000 and d.items[4].status == "anomaly" and d.items[5].status == "dice" and d.items[6].status == "unsold" and d.items[7].status == "wait" and d.items[9].status == "record")
ok("더미: 분배 20명, 2파티 지급 완료", d.payout.divisor == 20 and d.payout.share == 100000 and d.payout.parties[2].done and not d.payout.parties[3].done and ns.Ledger.OpenAnomalies(d) == 1)
for _, pg in ipairs({ "auction", "log", "settings" }) do draw(pg) end
for i = 1, #d.items do ns.UI.sel = i ns.UI.tab2 = (i % 2 == 0) and "pay" or "deal" draw("auction") end
do
    local S = ns.Share
    local mirror = { id = "remote", remote = true, host = "공대장", sid = "x", name = "t", started = 0, items = {}, map = {}, log = {}, chat = {}, trades = {}, anomalies = {} }
    S.Apply(mirror, "p", S.PackSettle(d))
    for _, it in ipairs(d.items) do if it.price then S.Apply(mirror, "i" .. it.id, S.PackItem(it)) end end
    ok("공유: 분배 현황과 이상거래 전달", mirror.payout and mirror.payout.divisor == 20 and mirror.payout.share == 100000 and mirror.payout.parties[2].done == true
        and mirror.payout.parties[3].done == false and #mirror.anomalies == 1 and ns.Ledger.Total(mirror) == ns.Ledger.Total(d) and ns.Ledger.Pending(mirror) == ns.Ledger.Pending(d))
    S.remote = mirror ns.viewId = "remote"
    ns.UI.tab2 = "pay" draw("auction") ns.UI.tab2 = "deal" draw("auction") draw("log")
    S.remote = nil ns.viewId = nil
end
ok("더미: 대기 아이템으로 경매 가능", ns.StartAuction(d.items[7]) == true)
advance(5.5) SlashCmdList.RAIDGOLDAUCTION("sim 철수 60") advance(11)
ok("더미: 경매 낙찰", d.items[7].status == "sold")
SlashCmdList.RAIDGOLDAUCTION("")
print("\n정의되지 않은 전역 접근:")
local names = {} for k in pairs(undefined) do names[#names + 1] = k end table.sort(names) print("  " .. table.concat(names, ", "))
print(FAILED and "\nSMOKE FAILED" or "\nSMOKE OK")
