-- 화면 확인용 더미 데이터. /rga demo 로 만든다. (설정 > 이 레이드 삭제로 지울 수 있다)
local _, ns = ...
local Ledger = ns.Ledger

local ITEMS = {   -- 아이템 번호, 등급
    { 16922, 4 }, { 17076, 4 }, { 18814, 4 }, { 17063, 4 }, { 17102, 4 }, { 16901, 4 }, { 18805, 4 }, { 17069, 4 },
    { 7910, 2 }, { 14047, 1 }, { 12811, 2 },
}
local COLOR = { [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee" }

local function linkOf(index)
    local id, q = ITEMS[index][1], ITEMS[index][2]
    local name, link
    if GetItemInfo then name, link = GetItemInfo(id) end
    if link and not ns.isSecret(link) then return link end
    return ("|c%s|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(COLOR[q], id, name or ("시험 아이템 " .. index))
end

local function sell(s, item, bids, gaveup)
    local top = bids[#bids]
    item.bids, item.gaveup = bids, gaveup or {}
    item.status, item.winner, item.price, item.paid, item.tSold = "sold", top.name, top.amount, 0, time()
    item.start, item.inc = 50, 10
    ns.Log(s, "pre", item.id, "경매 예고 (시작가 50골, 단위 10골)")
    ns.Log(s, "open", item.id, "경매 시작")
    for _, b in ipairs(bids) do
        s.chat[#s.chat + 1] = { t = time(), n = b.name, s = tostring(b.amount), i = item.id, q = Ledger.Seq(s) }
        ns.Log(s, "bid", item.id, ("%s %d골 입찰"):format(b.name, b.amount))
    end
    for _, name in ipairs(item.gaveup) do
        s.chat[#s.chat + 1] = { t = time(), n = name, s = "ㅈㅈ", i = item.id, q = Ledger.Seq(s) }
        ns.Log(s, "giveup", item.id, name .. " 포기")
    end
    ns.Log(s, "sold", item.id, ("낙찰: %s %d골"):format(top.name, top.amount))
end

function ns.MakeDemo()
    if ns.auction then ns.Print("경매 진행 중에는 더미 데이터를 만들 수 없습니다.") return end
    local s = ns.NewSession("더미 레이드 (화면 확인용)")
    local me = ns.Me()
    local it = {}
    for i = 1, #ITEMS do
        it[i] = ns.AddItem(s, linkOf(i), i <= 8 and me or (i % 2 == 0 and "지수" or "민수"), i == 10 and 4 or 1,
            i <= 3 and "라그나로스" or (i <= 6 and "청지기 이그젝큐투스" or "화산 심장부"), false)
    end
    for i = 1, 8 do it[i].auc, it[i].status = true, "wait" end

    -- 1) 거래완료
    sell(s, it[1], { { name = "철수", amount = 60 }, { name = "영희", amount = 70 }, { name = "철수", amount = 150 },
        { name = "영희", amount = 160 }, { name = "철수", amount = 200 } }, { "민수", "영희" })
    Ledger.ApplyTrade(s, { who = "철수", t = time(), gotMoney = 2000000, gaveItems = { it[1].link } })
    -- 2) 낙찰, 수금 대기
    sell(s, it[2], { { name = "영희", amount = 50 }, { name = "지수", amount = 300 }, { name = "영희", amount = 350 } }, { "지수" })
    -- 3) 낙찰, 일부만 수금
    sell(s, it[3], { { name = "지수", amount = 100 }, { name = "철수", amount = 110 }, { name = "지수", amount = 120 } }, { "철수" })
    Ledger.ApplyTrade(s, { who = "지수", t = time(), gotMoney = 500000 })
    -- 4) 이상거래: 낙찰가보다 20골 더 받음
    sell(s, it[4], { { name = "민수", amount = 80 } })
    Ledger.ApplyTrade(s, { who = "민수", t = time(), gotMoney = 1000000, gaveItems = { it[4].link } })
    -- 5) 주사위, 6) 유찰, 7~8) 대기
    ns.SetDice(it[5], true)
    it[6].status = "unsold"
    ns.Log(s, "unsold", it[6].id, "유찰 (입찰 없음)")

    -- 분배: 20명, 4개 파티, 2파티만 지급 완료
    local roster = { { name = me, group = 1 } }
    local names = { "철수", "영희", "민수", "지수", "현우", "서연", "도윤", "하은", "준서", "지아",
        "시우", "수아", "예준", "다은", "주원", "채원", "건우", "유나", "태민" }
    for i, name in ipairs(names) do
        roster[#roster + 1] = { name = name, group = math.floor(i / 5) + 1 }
    end
    Ledger.StartPayout(s, roster, me, "party", nil, time())
    Ledger.ApplyTrade(s, { who = "현우", t = time(), gaveMoney = s.payout.parties[2].expected })

    ns.UI.sel = it[2].id
    ns.UI.page = "auction"
    ns.Refresh()
    if ns.UI.frame then ns.UI.frame:Show() end
    ns.Print("더미 레이드를 만들었습니다. 대기 중인 아이템으로 경매 시작도 눌러 볼 수 있습니다. 지울 때는 설정 > 이 레이드 삭제.")
end
