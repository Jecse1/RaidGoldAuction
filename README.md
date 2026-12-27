# Raid Gold Auction (공대 경매)

WoW 포에버용 공격대 골드 경매(골팟) 애드온입니다. 공격대 채팅을 읽어 경매를 진행하고, 전리품·거래·분배를 기록합니다.

Runs raid loot gold auctions from raid chat for WoW Forever (interface 16001). The window and chat announcements are in Korean.

## 설치

- CurseForge 앱에서 "Raid Gold Auction" 검색 후 설치 (게임 버전: WoW Forever)
- 또는 [Releases](../../releases)의 zip을 `World of Warcraft\_forever_\Interface\AddOns` 에 풀기

## 사용

- `/rga` 또는 `/공대경매` : 창 열기
- 숫자 채팅 = 입찰, `ㅈㅈ` / `gg` = 포기(번복 불가)
- 자세한 설명은 `README.txt` 참고

골드와 아이템 거래는 사람이 직접 합니다. 애드온은 기록과 계산만 합니다.

## 개발

- 순수 로직: `Parser.lua`, `Auction.lua`, `Ledger.lua`
- 테스트: `python3 tests/test_logic.py .` , `python3 tests/run_smoke.py .` (lupa 필요)
- 배포: `v1.2.3` 형식의 태그를 푸시하면 GitHub Actions가 CurseForge와 GitHub Releases에 올립니다.

## 라이선스

MIT
