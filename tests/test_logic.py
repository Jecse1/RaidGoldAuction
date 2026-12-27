import sys, lupa.lua51 as lupa
ADDON = sys.argv[1]
lua = lupa.LuaRuntime(unpack_returned_tuples=True)
lua.execute(f'''
ns = {{}}
for _, f in ipairs({{"Parser","Auction","Roll","Ledger"}}) do
  local chunk = assert(loadfile("{ADDON}/"..f..".lua"))
  chunk("RaidGoldAuction", ns)
end
said, logs, ended = {{}}, {{}}, nil
function mk(o)
  said, logs, ended = {{}}, {{}}, nil
  o = o or {{}}
  o.link = "[검]"; o.now = o.now or 0
  o.say = function(t,k) said[#said+1] = t return SAY_RET end
  o.log = function(k,t) logs[#logs+1] = k..":"..t end
  o.onEnd = function(r, top, winners, price) ended = {{r=r, top=top, winners=winners, price=price}} end
  return ns.Auction.New(o)
end
function run(a, from, to) local n = math.floor((to - from) * 10 + 0.5) for i = 0, n do a:Tick(from + i / 10) end end
function sess() return {{items={{}}, log={{}}, anomalies={{}}, trades={{}}}} end
function item(s, o) o.id = #s.items+1; s.items[o.id] = o; return o end
''')
G = lua.globals()
P = lua.eval('ns.Parser.Parse')
fails = 0
def check(name, cond):
    global fails
    if not cond: fails += 1
    print(('PASS ' if cond else 'FAIL ') + name)
def said(): return list(G.said.values())

# ---- Parser
check('숫자 단독', P('150') == ('bid', 150))
check('골 접미', P('150골') == ('bid', 150) and P(' 150 골 ') == ('bid', 150) and P('150g') == ('bid', 150) and P('150G') == ('bid', 150))
check('쉼표', P('1,500') == ('bid', 1500))
check('문장 속 숫자 무시', P('150 가나요?') is None and P('ㅋㅋ 100') is None)
check('포기', P('gg') == 'giveup' and P('GG') == 'giveup' and P('ㅈㅈ') == 'giveup' and P(' ㅈㅈ ') == 'giveup')
check('포기 문장 무시', P('ㅈㅈ요 수고') is None and P('gg wp') is None)
check('0과 초대형 무시', P('0') is None and P('12345678') is None and P('') is None)

# ---- Auction: 예고 카운트
a = lua.eval('mk()')
check('예고 문구+5 즉시', said()[0].startswith('[검] 5초 후 경매를 시작합니다. (시작가 50골 / 10골 단위)') and said()[1] == '5')
check('예고 중 입찰 무효', a.OnChat(a, '철수', '60', 1.0) == 'invalid' and a.Top(a) is None)
lua.eval('run')(a, 0, 5.05)
check('카운트 5,4,3,2,1 후 시작', said()[1:7] == ['5','4','3','2','1','[검] 경매 시작! 50골부터 입찰하세요.'] and a.phase == 'open')
# 입찰
check('시작가 미달 무효', a.OnChat(a, '철수', '40', 6) == 'invalid')
check('첫 입찰', a.OnChat(a, '철수', '50', 6) == 'bid' and a.phase == 'wait')
check('동액/단위 미달 무효', a.OnChat(a, '영희', '50', 6.5) == 'invalid' and a.OnChat(a, '영희', '55', 6.5) == 'invalid')
check('최고 입찰자 재입찰 무효', a.OnChat(a, '철수', '100', 6.5) == 'invalid')
check('일반 입찰', a.OnChat(a, '영희', '60', 7) == 'bid')
check('점프 입찰 150', a.OnChat(a, '철수', '150', 8) == 'bid' and a.Top(a).amount == 150)
check('155 무효(160 미만)', a.OnChat(a, '영희', '155', 8.5) == 'invalid')
check('10단위가 아닌 165 무효', a.OnChat(a, '영희', '165', 9) == 'invalid' and a.Top(a).amount == 150)
check('124, 125, 179 무효', a.OnChat(a, '영희', '174', 9) == 'invalid' and a.OnChat(a, '영희', '175', 9) == 'invalid' and a.OnChat(a, '영희', '179', 9) == 'invalid')
check('무효 사유 기록', list(G.logs.values())[-1] == 'invalid:영희 179골 무효: 단위 불일치 (10골 단위만 가능)')
check('10단위 170 인정', a.OnChat(a, '영희', '170', 9) == 'bid' and a.Top(a).amount == 170)
# 5초 대기 후 카운트, 카운트 중 입찰 시 복귀
n = len(said())
lua.eval('run')(a, 9, 15.5)
check('5초 뒤 마감 임박+카운트', '170골 영희 마감 임박' in said()[n:] and a.phase == 'closing')
check('카운트 중 입찰 -> 대기 복귀', a.OnChat(a, '철수', '200', 15.6) == 'bid' and a.phase == 'wait')
lua.eval('run')(a, 15.6, 26)
check('낙찰', a.phase == 'done' and G.ended.r == 'sold' and G.ended.top.name == '철수' and G.ended.top.amount == 200)
check('낙찰 문구: 5,4,3,2,1,0 뒤 낙찰', said()[-1] == '[검] 200골 철수 낙찰!' and said()[-7:-1] == ['5','4','3','2','1','0'])
check('종료 후 채팅 무시', a.OnChat(a, '영희', '300', 27) is None)

# 낙찰 시점: 마지막 입찰 t=10 -> 대기 5초 -> 카운트 5초 -> t=20 낙찰
a = lua.eval('mk({pre=0})'); a.Tick(a, 0)
check('예고 0초면 즉시 시작', a.phase == 'open')
check('0초면 예고·카운트 없이 시작 문구만', said() == ['[검] 경매 시작! (시작가 50골 / 10골 단위)'])
check('0초 시작 직후 바로 입찰 가능', a.OnChat(a, 'Z', '50', 0.1) == 'bid'); a = lua.eval('mk({pre=0})'); a.Tick(a, 0)
a3 = lua.eval('mk({pre=3})'); lua.eval('run')(a3, 0, 3.1)
check('3초 설정이면 3,2,1 후 시작', said()[1:5] == ['3','2','1','[검] 경매 시작! 50골부터 입찰하세요.'] and a3.phase == 'open')
a = lua.eval('mk({pre=0})'); a.Tick(a, 0)
a.OnChat(a, 'A', '50', 10)
lua.eval('run')(a, 10, 19.8); check('19.8초엔 아직 진행', a.phase == 'closing')
lua.eval('run')(a, 19.9, 20.1); check('20초에 낙찰', a.phase == 'done' and G.ended.r == 'sold')

# 마감 카운트가 1 남았을 때의 입찰
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 10)
lua.eval('run')(a, 10, 19.0)
check('카운트 1까지 진행', said()[-1] == '1' and a.phase == 'closing')
check('카운트 1 직후(낙찰 0.9초 전) 입찰 인정', a.OnChat(a, 'B', '60', 19.1) == 'bid' and a.phase == 'wait' and a.Top(a).name == 'B')
lua.eval('run')(a, 19.1, 20.5)
check('원래 낙찰 시각(20초)이 지나도 낙찰되지 않음', a.phase != 'done' and G.ended is None)
lua.eval('run')(a, 20.5, 29.2)
check('새 입찰 기준으로 다시 5초 대기+5초 카운트 후 낙찰', a.phase == 'done' and G.ended.top.name == 'B' and G.ended.top.amount == 60)
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 10)
lua.eval('run')(a, 10, 19.9)
check('낙찰 0.1초 전 입찰도 인정', a.OnChat(a, 'B', '60', 19.95) == 'bid' and a.phase == 'wait')
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 10)
lua.eval('run')(a, 10, 20.0)
check('낙찰 공지 이후 입찰은 무시', a.phase == 'done' and a.OnChat(a, 'B', '60', 20.05) is None and G.ended.top.name == 'A')

# 마감 판정: "0"을 보내고, 그 0이 채팅으로 돌아오기 전에 도착한 입찰은 인정
G.SAY_RET = True
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 10)
lua.eval('run')(a, 10, 20.0)
check('카운트 끝에 0을 보내고 판정 대기', said()[-1] == '0' and a.phase == 'final' and G.ended is None)
check('0이 돌아오기 전에 도착한 입찰 인정', a.OnChat(a, 'B', '100', 20.1) == 'bid' and a.phase == 'wait' and a.Top(a).name == 'B')
check('늦게 돌아온 0은 무시(경매 계속)', a.ConfirmClose(a) == False and a.phase == 'wait')
lua.eval('run')(a, 20.1, 30.1)
check('다시 카운트 후 0 전송', said()[-1] == '0' and a.phase == 'final')
check('0이 돌아오면 낙찰 확정', a.ConfirmClose(a) == True and a.phase == 'done' and G.ended.top.name == 'B' and said()[-1] == '[검] 100골 B 낙찰!')
check('확정 뒤 입찰은 무시', a.OnChat(a, 'A', '500', 30.3) is None)
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 10); lua.eval('run')(a, 10, 20.0)
check('판정 대기 중 무효 입찰은 마감을 막지 않음', a.OnChat(a, 'B', '55', 20.1) == 'invalid' and a.phase == 'final')
lua.eval('run')(a, 20.0, 22.9); check('0이 안 돌아와도 3초 전엔 대기', a.phase == 'final')
lua.eval('run')(a, 22.9, 23.1); check('0이 끝내 안 돌아오면 3초 뒤 마감', a.phase == 'done' and G.ended.top.name == 'A')
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); lua.eval('run')(a, 0, 25.0)
check('무입찰도 0 전송 후 판정', a.phase == 'final' and said()[-1] == '0')
check('무입찰 판정 중 첫 입찰도 인정', a.OnChat(a, 'A', '50', 25.1) == 'bid' and a.phase == 'wait')
G.SAY_RET = None

# 시작가 79 같은 첫 입찰, 단위 5일 때
a = lua.eval('mk({pre=0})'); a.Tick(a, 0)
check('첫 입찰 79 무효, 80 인정', a.OnChat(a, 'A', '79', 1) == 'invalid' and a.OnChat(a, 'A', '80', 1) == 'bid')
a = lua.eval('mk({pre=0, inc=5})'); a.Tick(a, 0)
check('단위를 5로 바꾸면 55 인정, 57 무효', a.OnChat(a, 'A', '57', 1) == 'invalid' and a.OnChat(a, 'A', '55', 1) == 'bid')

# 끝난 경매 재개
a = lua.eval('mk({resume={bids={{name="A",amount=60},{name="B",amount=70}}, gaveup={"C"}}})')
check('재개: 예고 없이 이전 최고가에서 이어감', a.phase == 'wait' and a.Top(a).name == 'B' and a.Top(a).amount == 70 and said()[0] == '[검] 경매 재개! 현재 최고가 70골 B - 80골 이상 입찰하세요.')
check('재개: 이전 포기자는 여전히 입찰 불가', a.OnChat(a, 'C', '100', 1) == 'invalid')
check('재개: 이전 최고 입찰자의 재입찰은 무효', a.OnChat(a, 'B', '100', 1) == 'invalid')
check('재개: 누락됐던 입찰을 다시 받음', a.OnChat(a, 'A', '100', 2) == 'bid' and a.Top(a).amount == 100)
lua.eval('run')(a, 2, 12.2)
check('재개: 새 낙찰', a.phase == 'done' and G.ended.r == 'sold' and G.ended.top.name == 'A')
a = lua.eval('mk({resume={bids={{name="A",amount=60}}, gaveup={}}})'); lua.eval('run')(a, 0, 10.2)
check('재개 후 추가 입찰이 없으면 기존 낙찰자 그대로', a.phase == 'done' and G.ended.top.name == 'A' and G.ended.top.amount == 60)

# 금액 단위 옵션: 최소 인상폭(10)과 금액 단위를 따로 둔다
a = lua.eval('mk({pre=0, inc=10, step=5})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 1)
check('단위 5: 65 인정, 67 무효, 55는 인상폭 미달', a.OnChat(a, 'B', '55', 2) == 'invalid' and a.OnChat(a, 'B', '67', 2) == 'invalid' and a.OnChat(a, 'B', '65', 2) == 'bid')
a = lua.eval('mk({pre=0, inc=10, step=10, roundDown=true})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 1)
check('내림 옵션: 2657 -> 2650으로 인정', a.OnChat(a, 'B', '2657', 2) == 'bid' and a.Top(a).amount == 2650)
check('내림 안내 문구', said()[-1] == '최고가 2650골 - B (2657골에서 내림)')
check('내림 후 금액이 인상폭 미달이면 무효', a.OnChat(a, 'A', '2659', 3) == 'invalid' and a.Top(a).amount == 2650)
check('내림 옵션: 2668 -> 2660 인정', a.OnChat(a, 'A', '2668', 4) == 'bid' and a.Top(a).amount == 2660)

# 묶음 경매: 같은 아이템 2개 -> 상위 2명이 2등가에 낙찰
a = lua.eval('mk({pre=0, qty=2})'); a.Tick(a, 0)
check('묶음 시작 문구', said()[0] == '[검] x2 묶음 경매 시작! 상위 2명이 2등 가격에 낙찰 (시작가 50골 / 10골 단위)')
a.OnChat(a, 'A', '100', 1); a.OnChat(a, 'B', '110', 2); a.OnChat(a, 'C', '120', 3)
w = lua.eval('function(a) local w, p = a:Winners() return w[1].name, w[2].name, p, #w end')(a)
check('100,110,120 -> 낙찰권 C,B / 낙찰가 110', w == ('C', 'B', 110, 2))
check('입찰 알림에 낙찰권과 낙찰가', said()[-1] == '최고가 120골 - C / 낙찰권: C, B / 현재 낙찰가 110골')
check('낙찰권에 있는 2등의 포기는 무시', a.OnChat(a, 'B', 'ㅈㅈ', 3.5) == 'ignored')
check('낙찰권 밖 A가 포기 -> 경쟁자 전원 포기로 즉시 카운트', a.OnChat(a, 'A', 'ㅈㅈ', 4) == 'giveup' and a.phase == 'closing')
check('마감 임박 문구', '마감 임박 - 낙찰 예정: C, B (각 110골)' in said())
lua.eval('run')(a, 4, 9.2)
r = lua.eval('function() return ended.r, #ended.winners, ended.winners[1].name, ended.winners[2].name, ended.price end')
check('묶음 낙찰: 2명, 각 110골', a.phase == 'done' and said()[-1] == '[검] x2 낙찰! C, B - 각 110골')
a = lua.eval('mk({pre=0, qty=3})'); a.Tick(a, 0)
for n, v, t in (('A','50',1),('B','60',2),('C','70',3),('D','80',4),('A','90',5)):
    a.OnChat(a, n, v, t)
w = lua.eval('function(a) local w, p = a:Winners() return w[1].name .. w[2].name .. w[3].name, p end')(a)
check('3개 묶음: 한 사람은 최고 입찰만 계산, 3등가', w == ('ADC', 70))
check('2등(낙찰권)도 다시 올려 부를 수 있음', a.OnChat(a, 'D', '100', 6) == 'bid')
check('최고 입찰자의 재입찰은 여전히 무효', a.OnChat(a, 'D', '110', 6.5) == 'invalid')
a = lua.eval('mk({pre=0, qty=2})'); a.Tick(a, 0); a.OnChat(a, 'A', '100', 1); lua.eval('run')(a, 1, 11.2)
check('입찰자가 수량보다 적으면 그 사람만 본인 입찰가로 낙찰, 나머지 유찰', a.phase == 'done' and said()[-1] == '[검] x1 낙찰! A - 각 100골 (남은 1개 유찰)')
a = lua.eval('mk({pre=0, qty=2})'); a.Tick(a, 0); a.OnChat(a, 'A', '100', 1); a.OnChat(a, 'B', '110', 2)
check('입찰자 2명이 모두 낙찰권이면 포기로 조기 마감되지 않음', a.phase == 'wait')
a = lua.eval('mk({pre=0, qty=7})'); check('묶음은 최대 3개', a.qty == 3)

# 포기
a = lua.eval('mk({pre=0})'); a.Tick(a, 0)
check('입찰 전 포기 기록', a.OnChat(a, '민수', 'ㅈㅈ', 1) == 'giveup')
check('포기자 입찰 무효', a.OnChat(a, '민수', '50', 2) == 'invalid')
a.OnChat(a, 'A', '50', 3); a.OnChat(a, 'B', '60', 4)
check('최고 입찰자 ㅈㅈ 무시', a.OnChat(a, 'B', 'ㅈㅈ', 4.5) == 'ignored' and not a.gaveup['B'])
check('경쟁자 전원 포기 -> 즉시 카운트', a.OnChat(a, 'A', 'gg', 5) == 'giveup' and a.phase == 'closing')
check('카운트 중 새 입찰로 재개', a.OnChat(a, 'C', '70', 6) == 'bid' and a.phase == 'wait')
check('포기자 A 재입찰 무효(낙장불입)', a.OnChat(a, 'A', '500', 6.5) == 'invalid' and a.Top(a).amount == 70)
check('B 포기 -> 다시 즉시 카운트', a.OnChat(a, 'B', 'ㅈㅈ', 7) == 'giveup' and a.phase == 'closing')
# 단독 입찰자는 포기 없이 조기 종료 안 함
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 1)
check('단독 입찰은 대기 유지', a.phase == 'wait')
# 유찰
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); lua.eval('run')(a, 0, 19.9)
check('20초 전엔 대기', a.phase == 'open')
lua.eval('run')(a, 20, 25.1)
check('무입찰 유찰', a.phase == 'done' and G.ended.r == 'unsold' and said()[-1] == '[검] 유찰')
# 취소/되돌리기/즉시마감
a = lua.eval('mk({pre=0})'); a.Tick(a, 0); a.OnChat(a, 'A', '50', 1); a.OnChat(a, 'B', '1500', 2)
check('입찰 취소 -> 직전 최고가', a.Undo(a, 3) and a.Top(a).name == 'A' and a.phase == 'wait')
check('취소 후 B 재입찰 가능', a.OnChat(a, 'B', '150', 4) == 'bid')
a.Undo(a, 5); a.Undo(a, 5)
check('모두 취소 -> 시작가', a.Top(a) is None and a.phase == 'open' and a.MinBid(a) == 50)
a.OnChat(a, 'A', '50', 6)
check('즉시 마감', a.ForceEnd(a) and G.ended.r == 'sold')
a = lua.eval('mk()'); check('예고 중 취소', a.Cancel(a) and G.ended.r == 'cancel' and a.phase == 'done')

# ---- Ledger
Lg = lua.eval('ns.Ledger')
fm = Lg.FormatMoney
check('금액 표기', fm(1234567) == '123골 45실 67코' and fm(500000) == '50골' and fm(0) == '0골')
s = lua.eval('sess()')
it1 = lua.eval('item')(s, lua.table(itemID=100, status='sold', winner='철수', price=150, tSold=1))
it2 = lua.eval('item')(s, lua.table(itemID=200, status='sold', winner='철수', price=50, tSold=2))
it3 = lua.eval('item')(s, lua.table(itemID=300, status='sold', winner='영희', price=100, tSold=3))
it4 = lua.eval('item')(s, lua.table(itemID=400, status='dice'))
check('낙찰 합계/정산/미수', Lg.SoldTotal(s) == 3000000 and Lg.Total(s) == 0 and Lg.Pending(s) == 3000000)
check('수락 전 초과 경고', Lg.ExcessIfAccepted(s, '철수', 2000000) == 0 and Lg.ExcessIfAccepted(s, '철수', 2100000) == 100000 and Lg.ExcessIfAccepted(s, '민수', 10000) == 10000)
Lg.ApplyTrade(s, lua.table(who='철수', t=10, gotMoney=1000000, gaveItems=lua.table('|Hitem:100:0|h[검]|h')))
check('부분 입금은 낙찰 유지+전달 기록', it1.status == 'sold' and it1.paid == 1000000 and it1.delivered)
Lg.ApplyTrade(s, lua.table(who='철수', t=11, gotMoney=1000000))
check('누적 입금 -> 순서대로 거래완료', it1.status == 'done' and it2.status == 'done' and Lg.Total(s) == 2000000)
Lg.ApplyTrade(s, lua.table(who='영희', t=12, gotMoney=1200000))
check('초과 수령 -> 이상거래, 완료 전환 안 함', it3.status == 'anomaly' and Lg.OpenAnomalies(s) == 1 and Lg.Total(s) == 2000000)
Lg.ApplyTrade(s, lua.table(who='영희', t=13, gaveMoney=200000))
check('초과분 반환 -> 해소+거래완료', it3.status == 'done' and Lg.OpenAnomalies(s) == 0 and Lg.Total(s) == 3000000)
Lg.ApplyTrade(s, lua.table(who='민수', t=14, gotMoney=50000))
check('미낙찰자 입금 -> 이상거래', Lg.OpenAnomalies(s) == 1 and Lg.Total(s) == 3000000)
Lg.ApplyTrade(s, lua.table(who='민수', t=15, gaveItems=lua.table('|Hitem:300:0|h[방패]|h')))
check('낙찰자 아닌 사람에게 전달 -> 이상거래', Lg.OpenAnomalies(s) == 2 and not it3.delivered)
Lg.ApplyTrade(s, lua.table(who='민수', t=16, gaveItems=lua.table('|Hitem:400:0|h[반지]|h')))
check('주사위 아이템 전달 기록', it4.delivered and it4.winner == '민수' and Lg.SoldTotal(s) == 3000000)
# 분배
roster = lua.eval('{ {name="공대장",group=1},{name="철수",group=1},{name="영희",group=1},{name="민수",group=2},{name="지수",group=2} }')
p = Lg.StartPayout(s, roster, '공대장', 'party', None, 20)
check('기본 분배 인원=공대원 수, 1인당', p.divisor == 5 and p.share == 600000)
check('파티 몫(공대장 본인 제외)', p.parties[1].expected == 1200000 and p.parties[2].expected == 1200000 and p.parties[1].first == '철수')
Lg.SetPayoutDivisor(s, 6, 21)
check('분배 인원 변경 재계산', p.share == 500000 and p.parties[2].expected == 1000000)
n_an = Lg.OpenAnomalies(s)
Lg.ApplyTrade(s, lua.table(who='철수', t=22, gaveMoney=1000000))
check('파티 1번 지급 완료', p.parties[1].done and p.parties[1].to == '철수' and Lg.OpenAnomalies(s) == n_an)
Lg.ApplyTrade(s, lua.table(who='지수', t=23, gaveMoney=900000))
check('금액 불일치 -> 이상거래, 미완료', not p.parties[2].done and Lg.OpenAnomalies(s) == n_an + 1 and not Lg.PayoutDone(s))
Lg.ApplyTrade(s, lua.table(who='지수', t=24, gaveMoney=100000))
check('잔액 지급 -> 분배 완료', p.parties[2].done and Lg.PayoutDone(s))
# 거래창 도우미용 계산
s3 = lua.eval('sess()')
i31 = lua.eval('item')(s3, lua.table(itemID=1, name='투구', status='sold', winner='철수', price=100, tSold=1))
check('줄 아이템 목록', len(list(Lg.ItemsToGive(s3, '철수').values())) == 1 and len(list(Lg.ItemsToGive(s3, '영희').values())) == 0)
check('분배 전에는 줄 금액 없음', Lg.PayDue(s3, '철수') == 0)
Lg.ApplyTrade(s3, lua.table(who='철수', t=1, gotMoney=1200000, gaveItems=lua.table('|Hitem:1:0|h[투구]|h')))
check('초과 수령 시 줄 금액 = 초과분 반환', Lg.PayDue(s3, '철수')[0] == 200000 and Lg.PayDue(s3, '철수')[1] == 'refund' and len(list(Lg.ItemsToGive(s3, '철수').values())) == 0)
Lg.ApplyTrade(s3, lua.table(who='철수', t=2, gaveMoney=200000))
Lg.StartPayout(s3, roster, '공대장', 'party', None, 3)
check('분배 중 줄 금액 = 파티 몫', Lg.PayDue(s3, '민수')[0] == s3.payout.parties[2].expected and Lg.PayDue(s3, '민수')[1] == 'payout' and Lg.PayDue(s3, '없는사람') == 0)
Lg.ApplyTrade(s3, lua.table(who='민수', t=4, gaveMoney=s3.payout.parties[2].expected))
check('지급 후에는 줄 금액 없음', Lg.PayDue(s3, '지수') == 0)

s2 = lua.eval('sess()'); lua.eval('item')(s2, lua.table(itemID=1, status='done', winner='a', price=100))
p2 = Lg.StartPayout(s2, roster, '공대장', 'each', 3, 1)
check('개별 지급: 나눠 떨어지지 않으면 내림', p2.share == 333333 and p2.people['철수'].expected == 333333 and p2.people['공대장'] is None)
Lg.ApplyTrade(s2, lua.table(who='철수', t=2, gaveMoney=333333))
check('개별 지급 완료 체크', p2.people['철수'].done and not Lg.PayoutDone(s2))

# ---- Roll (주사위)
lua.execute("""
R = ns.Roll
function mkroll(o)
  said, logs, ended = {}, {}, nil
  o.say = function(t,k) said[#said+1] = t return true end
  o.log = function(k,t) logs[#logs+1] = k..":"..t end
  o.onEnd = function(r, w, ties) ended = {r=r, w=w, ties=ties} end
  return R.New(o)
end
function judge(mode, ...)
  local rolls, a = {}, {...}
  for i = 1, #a, 2 do rolls[#rolls+1] = {name=a[i], n=a[i+1]} end
  local w, ties = R.Judge(rolls, mode)
  return w and w.name or nil, #ties
end
""")
RP = lua.eval('function(t, f) local p, o = R.MakePattern(f) return R.Parse(t, p, o) end')
KO = '%s님이 주사위를 굴려 %d|1이;가; 나왔습니다. (%d-%d)'
check('주사위 문구: 화면에서 본 형식', RP('Jecse Jecse님이 주사위를 굴려 26이 나왔습니다. (1-100)', KO) == ('Jecse Jecse', 26, 1, 100))
check('주사위 문구: 조사 가', RP('어 휴님이 주사위를 굴려 2가 나왔습니다. (1-100)', KO) == ('어 휴', 2, 1, 100))
check('주사위 문구: 문구 틀 없이도 인식', RP('철수님이 주사위를 굴려 100이 나왔습니다. (1-100)', None) == ('철수', 100, 1, 100))
check('주사위 문구: 영문 틀', RP('Bob rolls 55 (1-100)', '%s rolls %d (%d-%d)') == ('Bob', 55, 1, 100))
check('주사위 문구: 순서 지정 틀', RP('55 von Bob (1-100)', '%2$d von %1$s (%3$d-%4$d)') == ('Bob', 55, 1, 100))
check('주사위 문구: 다른 시스템 문구 무시', RP('철수님이 아이템을 획득했습니다: [검].', KO) is None and RP('주사위 100', KO) is None)
J = lua.eval('judge')
check('하이: 최고값 당첨', J('high', 'a', 10, 'b', 98, 'c', 50) == ('b', 0))
check('로우: 최저값 당첨', J('low', 'a', 10, 'b', 98, 'c', 50) == ('a', 0))
check('로우: 1 동수 둘 다 탈락, 다음 최저 당첨', J('low', 'a', 1, 'b', 1, 'c', 7, 'd', 40) == ('c', 1))
check('하이: 최고 동수 탈락, 다음 최고 당첨', J('high', 'a', 100, 'b', 100, 'c', 99, 'd', 3) == ('c', 1))
check('동수는 순위와 무관하게 전부 탈락', J('high', 'a', 98, 'b', 50, 'c', 50, 'd', 20, 'e', 20) == ('a', 2))
check('전원 동수면 당첨자 없음', J('high', 'a', 5, 'b', 5) == (None, 1))
check('참여 없음', J('low') == (None, 0))
check('한 명만 굴려도 당첨', J('low', 'a', 77) == ('a', 0))

r = lua.eval('mkroll({piles={high={"[검]","[방패]"}, low={"[활]"}}, time=15, isMember=function(n) return n ~= "외부인" end})')
r.Tick(r, 0)
check('주사위 시작 공지 (하이·로우 함께)', said()[0].startswith('[주사위]') and '가장 높은 사람이 하이, 가장 낮은 사람이 로우' in said()[0] and '15초' in said()[0] and said()[1] == '하이 : [검] [방패]' and said()[2] == '로우 : [활]')
check('주사위 접수', r.OnRoll(r, '철수', 40, 1, 100, 1) is True and r.OnRoll(r, '영희', 7, 1, 100, 2) is True)
check('두 번째 굴림 무효 (처음 값 유지)', r.OnRoll(r, '영희', 1, 1, 100, 3) is False and r.seen['영희'] == 7)
check('1-100 아닌 주사위 무효', r.OnRoll(r, '민수', 1, 1, 10, 3) is False and r.OnRoll(r, '민수', 3, 1, 1000, 3) is False)
check('공대원 아닌 사람 무시', r.OnRoll(r, '외부인', 1, 1, 100, 3) is False)
check('무효 후 정상 굴림은 인정', r.OnRoll(r, '민수', 7, 1, 100, 4) is True)
r.OnRoll(r, '길동', 88, 1, 100, 4); r.OnRoll(r, '순이', 12, 1, 100, 4)
lua.eval('function(r) for i = 1, 99 do r:Tick(i / 10) end end')(r)
check('마감 전에는 진행 중', r.phase == 'open' and G.ended is None)
lua.eval('function(r) for i = 100, 151 do r:Tick(i / 10) end end')(r)
check('마감 5초 전 예고', any('마감 5초 전' in t for t in said()))
check('한 번 굴려 하이·로우 동시 판정: 7 동수 탈락, 하이 길동(88), 로우 순이(12)', G.ended.r == 'won' and G.ended.w.high.name == '길동' and G.ended.w.low.name == '순이')
check('결과 공지 한 줄 + 아이템 줄', '하이 당첨: 길동 (88) / 로우 당첨: 순이 (12) / 동수 탈락: 7(영희, 민수)' in said()[-3] and said()[-2] == '하이 당첨 길동 : [검] [방패]' and said()[-1] == '로우 당첨 순이 : [활]')
check('마감 후 굴림 무시', r.OnRoll(r, '바다', 1, 1, 100, 20) is False)
b = lua.eval('function(r) local b = r:Board() return b[1].name, b[1].win, b[#b].tied, b[3].name, b[3].win end')(r)
check('순위판: 하이/로우 당첨과 동수 표시', b[0] == '길동' and b[1] == '하이' and b[2] is True and b[3] == '순이' and b[4] == '로우')

r = lua.eval('mkroll({piles={high={"[검]"}, low={"[활]"}}, time=15})')
r.Tick(r, 0); r.OnRoll(r, '혼자', 50, 1, 100, 1); r.ForceEnd(r)
check('한 명만 굴리면 하이·로우 모두 그 사람', G.ended.w.high.name == '혼자' and G.ended.w.low.name == '혼자')
r = lua.eval('mkroll({piles={low={"[활]"}}, time=15})')
r.Tick(r, 0)
check('로우 칸만 있을 때 공지', '가장 낮은 사람이 로우 아이템' in said()[0] and said()[1] == '로우 : [활]' and len(said()) == 2)
r.OnRoll(r, 'a', 9, 1, 100, 1); r.OnRoll(r, 'b', 3, 1, 100, 1); r.ForceEnd(r)
check('로우만: 최저 당첨, 하이 당첨 없음', G.ended.w.low.name == 'b' and G.ended.w.high is None and '로우 당첨: b (3)' in said()[-2])
r = lua.eval('mkroll({piles={high={"[검]"}}, time=15})')
r.Tick(r, 0); lua.eval('function(r) for i = 1, 151 do r:Tick(i / 10) end end')(r)
check('참여 없음: 당첨자 없음 공지', G.ended.r == 'none' and '당첨자 없음 (참여 없음)' in said()[-1])
r = lua.eval('mkroll({piles={high={"[검]"}}, time=15})')
r.Tick(r, 0); r.OnRoll(r, 'a', 9, 1, 100, 1); r.OnRoll(r, 'b', 9, 1, 100, 1); r.ForceEnd(r)
check('즉시 마감 + 전원 동수', G.ended.r == 'none' and '전원 동수 탈락' in said()[-1])
r = lua.eval('mkroll({piles={high={"[검]"}}, time=15})')
r.Tick(r, 0); r.OnRoll(r, 'a', 9, 1, 100, 1); r.Cancel(r)
check('취소', G.ended.r == 'cancel' and r.phase == 'done')
long = lua.eval('function() local t = {} for i = 1, 6 do t[i] = string.rep("x", 90) end local l = R.LinkLines(t, "") local m = 0 for _, v in ipairs(l) do m = math.max(m, #v) end return #l, m end')()
check('링크 줄 나눔: 한 줄 255자 이하', long[0] == 3 and long[1] <= 240)

# ---- 주사위 아이템 거래 인식
s3 = lua.eval('sess()')
lua.eval('item')(s3, lua.table(itemID=11, status='dice', winner='철수', rollN=40))
lua.eval('item')(s3, lua.table(itemID=12, status='dice', de=True))
lua.eval('item')(s3, lua.table(itemID=13, status='dice'))
check('건넬 아이템에 주사위 당첨 포함', len(list(Lg.ItemsToGive(s3, '철수').values())) == 1)
Lg.ApplyTrade(s3, lua.table(who='영희', t=1, gaveItems=lua.table('|Hitem:11|h[a]|h')))
check('당첨자 아닌 사람에게 전달: 이상거래', Lg.OpenAnomalies(s3) == 1 and not s3['items'][1].delivered)
Lg.ApplyTrade(s3, lua.table(who='철수', t=2, gaveItems=lua.table('|Hitem:11|h[a]|h')))
check('당첨자에게 전달', s3['items'][1].delivered is True)
Lg.ApplyTrade(s3, lua.table(who='민수', t=3, gaveItems=lua.table('|Hitem:12|h[b]|h')))
check('뽀각 아이템을 담당에게 넘김: 당첨 처리 안 함', s3['items'][2].deGiven == '민수' and s3['items'][2].winner is None and not s3['items'][2].delivered)
Lg.ApplyTrade(s3, lua.table(who='민수', t=4, gaveItems=lua.table('|Hitem:13|h[c]|h')))
check('애드온 밖에서 굴린 주사위: 받은 사람을 당첨자로', s3['items'][3].delivered is True and s3['items'][3].winner == '민수')

print(f'\n{fails} failed')
sys.exit(1 if fails else 0)
