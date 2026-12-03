# 발송 패킷 R16f-Bob-O04P — O-04 온보딩 마무리 ② 서약 칸의 결과 문장(계약 v1.45 전제 · R16 뒤 추가 3장째 · M8 `ui_shell` · 🆕 이 화면에서 통과한 서약 슬롯 하나를 화면을 떠날 때까지 그 자리·그 키에 그대로 둔다 · 기존 lib 1파일 «29 1» + 새 테스트 파일 1 · 🔴 «정확히 N» 무변경(라벨 37 · 배럴 23 · 주입 23 · PNG 100) · 새 PNG 0 · 크기 작음 — 1회차 merge 목표)

> ✅ **병합**(2026-12-02 · PR #401 squash `d91bf8d9` · 발주자 «#401 병합해» · C4 1회차 merge(C4 정정 0 · 코드 정정 0 · 보고 표기 1 기록 — ② 의 «까닭:» 줄 자리) · Bob 구현 커밋 3(head `66cb7855`) · PR 대행 게시 · CI 3/3 · `ui_shell` 511 → **534** · PNG 100 그대로 · 예고 변이 42/42 + 동등 5 · 실 조립 = ② 만 남음 · 판정 댓글 7335139627 · 병합 직전 main `63fa757d`(#398) 와 합친 트리 재시험(+534 · 계약 +772 ~30) · squash 트리 = 시험한 트리 `4cedd64c` — `_완료/` · 다시 보내지 않음)
> ▶ **보낼 수 있음(「푸시해」 뒤 — 이 줄이 `origin/main` 에 있으면 조건은 풀린 것)**(2026-12-02 · 조립 자리 = 앱 worktree `C:/Work/AAQ-claude-r318`(가지 `docs/r318-265a-card` · 밑동 `origin/main` `d678235f` = #394 · `contractVersion` `'1.45.0'`)) · ✅ 드라이런(1회차 콜드 리드 막힘 1 → 고침 → 2회차 막힘 0 · 아래 «드라이런:» 줄) · ✅ 확인 = 권고대로(통합 담당 결정 · 발주자 위임 — 권고대로 · 아래 «확인» ①~⑩) · ✅ 선행 0(열린 계약 창과 무관 — 계약 판이 올라가도 0단계가 멈추지 않는다) · ✅ 질문 파일 빈 표 `docs/ai-context/inbox/O04P_questions.md`(조립 기록 커밋 · 다음 번호 Q1 · A1) · ✅ `send/README.md` 표 줄 · ⬜ 「푸시해」 · 🔴 **`R16g` 보다 먼저 보낸다**(아래 «보내는 차례» 줄).
> 만든 날 2026-12-01 ~ 02 · 원문 = 설계 `10_리뷰/2026-12-01_O-04_서약칸_결과문장_카드초안.md`(K-1 ~ K-4 · 시험 목록 10 · 13 §8 R292) + 01 §8 미결 265 ⓐ(«통과하면 엔진 `onboardingFinishVmOf` 가 그 단계의 `slotId` 를 비우고 화면 `_StageBlock` 이 슬롯째 뺀다 → 칸 안의 결과 문장이 같이 사라진다») · 04 §9-5(`O-04`) · K23(«슬롯 = 열려 있을 때만») + 계약 코드 `packages/domain_contracts/lib/src/dto/onboarding.dart`(`OnboardingFinishStage.slotId` · `state`) · `lib/src/labels/onboarding_codes.dart`(`OnboardingSlotIds.pledgeWrite`) + 실물 칸 `packages/ui_safety/lib/src/pledge/pledge_panel.dart`(`PledgePanel` — 결과 문장을 제 State 에만 든다 · #370 «결과 + 서약 세 줄 · 버튼·입력 칸 0») + 카드 꼴 = 직전 셸 카드 `_완료/R16e-Bob-H01HL.md`(0~6 절 · 쓰기 단계 · 저장 파일 세 번 나눠 쓰기 · 명령이 채우는 수) · 같은 화면의 앞 카드 `_완료/R15c-Bob-O04.md` · 12 §3 공통 조문(사전검사 ① 줄 · `--factory-if 0`).
> 사전 조건(2026-12-02 조립 실측 · `origin/main` `d678235f` = #394(계약 v1.45 · R312) 뒤 · `packages/ui_shell` 하위 트리는 조립을 시작한 `ea89531e`(#392)와 같음 · `contractVersion` `'1.45.0'`) — `ui_shell` = 라벨 **37** · 배럴 export **23** · 주입 **23** · PNG **100** · lib 의 `OnboardingSlotIds` **0** · `_kept` **0** · 시작 기준 = `flutter test`(packages/ui_shell) **+511**(✅ 조립 실측) · 끝 기대 = N + **23**(`onboarding_finish_kept_test` 경우 23 · 줄 14) · 끝 = **+534**(✅ 조립 시제품) · `domain_contracts` `dart test` «+756 ~30»(✅ 조립 시제품 — 새 lib 글자가 계약 시험에 막히지 않음 · 이 카드 몫 0) · 🔵 초안의 밑동 `83f6f38e`(계약 1.42.0)과 지금 main 사이 `packages/ui_shell` 커밋 0(하위 트리 `cd152dc0` 그대로).
> 🔀 **나눔 판정(K26 임계 = 새 `testWidgets(`·`test(` 줄 ≤ 33 · lib ≤ +900 · PNG ≤ 16 · 원천+쓰기 ≤ 5)** — 줄 **14** · lib **+29 / −1**(기존 1파일) · 새 PNG **0** · 원천 0 · 쓰기 0(새 구독·주입 0 — 같은 `_finishProvider` 를 한 번 더 듣는다) → **한 장** · 다섯째 축 «새 테스트 파일 줄 수» = **391**줄(dart format 뒤 · < 750) → 쓰기 단계 = **10 답**(골든 단계 0).
> 카드 기본값(✅ 통합 담당 결정 = 권고대로 — 발주자 위임 · 아래 «확인» · 🔴 코드가 정본): ⓐ 남길 칸 = **② 서약 하나**(`OnboardingSlotIds.pledgeWrite` — 🔴 ③ 생체 · ④ 셀프테스트 · ⑤ 복구 카드는 끝난 뒤에도 버튼·입력 칸이 살아 있어 **빼야** 한다 — 실 조립 시제품 실측 R292 · 다시 논하지 않는다) ⓑ 상태 = `_OnboardingFinishState` 의 `_kept`(단계 차례 → 슬롯 이름) · `static const Set<String> _keepable`(하나) ⓒ **적는 때** = 읽기 모델이 바뀔 때(`ref.listen` · 앞 VM ↔ 뒤 VM): 앞에 슬롯이 있었고(남길 수 있는 이름) ∧ 뒤에 슬롯이 없고 ∧ 뒤 상태 = `StepState.verified` ⓓ **걷는 때** = 뒤에 슬롯이 다시 있거나(받은 칸을 그린다) · 뒤 상태가 `verified` 가 아니다 · 앞 VM 없음(들어올 때) = 적지 않는다 · 화면을 떠나면 State 와 같이 사라진다(저장 0) ⓔ **그리기** = `_StageBlock` 이 `stage.slotId ?? kept` 를 **지금과 같은 자리·같은 키**(`o04-slot-$index`)에 — 키·자리·감싸는 위젯이 바뀌면 칸의 State(결과 문장)가 새로 만들어져 고침이 헛일이 된다 · 빌더 null = 지금처럼 부재 ⓕ 셸이 하지 않는 것 = 슬롯 위젯 들여다보기 · 결과 글자 들고 있기 · 새 글자·라벨·주입·배럴 · 확인 대화 · 스크롤(② 칸이 스스로 `Scrollable.ensureVisible` — #370) · 엔진·계약·앱·골든 ⓖ 새 파일 = `test/onboarding_finish_kept_test.dart` 하나(가짜 칸 `StateSlot` 도 이 파일 안 · 기존 테스트·`test/shell_fakes.dart` 무수정) ⓗ 새 PNG 0 · 기존 PNG 100 재생성 0(표본 = 들어올 때 앞 VM 없음 → 지금과 같은 그림 · ✅ 조립 시제품 +511 무변화).
> 🔴 **카드 덮개 필수 문장** — «**남기는 것은 서약 칸 하나** — 생체·셀프테스트·복구 카드 칸은 통과하면 지금처럼 빠진다(복구 코드 입력 칸이 화면에 다시 서면 안 된다)» · «**같은 자리·같은 키·같은 위젯 나무** — 칸의 State 가 이어져야 결과 문장이 남는다 · 셸은 결과 글자를 들지 않는다» · «**이 화면에서 통과했을 때만** — 들어올 때 이미 통과 = 칸 0 · 통과가 아니면 남기지 않음 · 통과가 풀리거나 슬롯이 다시 서면 걷음 · 떠나면 사라짐(저장 0)» · «**단계 차례 상수 0 · 새 글자 0** — 라벨 +0 · 주입 +0 · 배럴 +0 · PNG +0 · 기존 테스트·계약·엔진·`apps/`·다른 `ui_*` 무변경».
> ✅ **확인 = 권고대로(통합 담당 결정 2026-12-01 · 발주자 위임 — 권고대로 · ①~⑩)** — ① 남길 이름 = 셸 안의 계약 사전 상수 하나(`OnboardingSlotIds.pledgeWrite`) — 🔵 계약 주석 «`ui_shell` 은 이름을 해석하지 않는다 — 주입된 슬롯 빌더에 그대로 넘긴다»(`onboarding_codes.dart`)의 **예외 하나**(위젯을 고르지 않는다 · «통과 뒤 남길지»만 본다 · 선례 = R16d `OpsSlotIds.killSwitch` · 주석 한 줄 = 01 §8 **미결 332** · Claude · 다음 계약 창) · 대안 ⓐ 엔진 VM 새 칸(«남김») — 비권고: 계약 창 + 엔진 + 표본(표시 문제 하나에 과함) · 대안 ⓑ 조립 앱이 이름 집합을 주입 — 비권고: 주입 +1(«정확히 N») ② 테스트 = **새 파일 하나**(초안 «`onboarding_finish_test.dart` 에 더한다» 대신 — 기존 테스트·공용 fakes 무수정이라 정적 T18 이 «그 밖 0줄» 을 그대로 지킨다) ③ 골든 = 0(남은 칸의 그림 = 열린 칸의 그림 + 단계 아이콘 — 조립 앱 위젯 몫이라 셸 골든이 볼 것이 없다) ④ 초안 시험 10 에 넷 더함 = KP-11(③ 칸이 같은 목록에서 열린다 — 실제 엔진이 내는 꼴) · KP-12(같은 단계에 다른 슬롯이 서면 걷는다 — ⓓ) + KP-13(글 줄이 있는 단계에서 칸이 글 줄·기대치 **아래** — 서약 단계 표본에는 글 줄이 없어 KP-01 로는 자리 옮김이 살았다) · KP-14(목록 길이가 다를 때 오류 0 — `elementAtOrNull`) + KP-01 단계 블록 글자 전부(셸 글자 0) ⑤ R15c 정적 Q37 «state 비교 0» 의 예외 = 이 카드 `StepState.verified` 비교 하나(단계를 여는 데 쓰지 않는다 — 열림 = 엔진 · T09 «정확히 2») ⑥ 읽기 오류가 끼면(`o04-fail`) 칸이 나무에서 빠져 State 가 사라진다 — 다시 읽은 뒤 서약 칸은 새 State 로 서고 결과 문장은 없다(서약 세 줄은 원장이 낸다 · 예외 0 · 조립 실측) — 그대로 둔다 ⑦ 사전검사 ① = `--collection-if 0 --factory-if 0` · ② = ① + `--report`(🔴 `--golden-prefix`·`--goldens` 없음 — 골든 표 0) ⑧ 커밋 = 둘((1) lib (2) 테스트) · 질문 행이 있을 때만 (3) ⑨ 질문 파일 = 새 빈 표 `O04P_questions.md`(R16e 선례 — 카드마다 · 기대 = 새 행 0) ⑩ 제출 글의 ④ = «없음» 기대 · N4(골든 dy) 없음 · N10 울타리 8.
> 🔵 **판독 빈틈 → 이 카드가 정함**: 초안 K-1 «이 화면에서 통과한 슬롯» = 사람이 이 칸을 눌렀는지는 보지 않는다(앞 VM 에 슬롯이 있었고 뒤 VM 이 통과면 남긴다) · `ListView` 가 화면 밖 먼 칸을 버리면 그 칸의 결과 문장도 사라진다(지금도 그렇다 · 코드로만 · 이 카드 밖) · ③④⑤ 칸의 «끝난 모습»(버튼·입력 0)을 만들어 남기는 일 = 이 카드 밖(조립 앱 · Claude · 얻는 것이 작아 새 미결도 열지 않음).
> 🆕 **조립 시제품**(통합 담당 · 2026-12-01 ~ 02 · 앱 worktree `C:/Work/AAQ-claude-r318d`(`ea89531e`) · 다시 잼 = `C:/Work/AAQ-claude-r318e`(`d678235f` — `ui_shell` 하위 트리 `cd152dc0` 같음) 작업 트리 · 🔴 커밋 0 · 푸시 0 · 이 카드 글자 = 그 파일에서 기계로 옮김): lib numstat «29 1» · dart format 0 changed · analyze «No issues found!» · 새 테스트 391줄 «+23» · 전체 «+534»(기존 511 무수정 통과 · PNG 100 바이트 그대로) · domain_contracts «+756 ~30» · 정적(아래 30줄) 125줄 · EXIT:1 12 · EXIT:0 18 · 사전검사 ① 🔴 0 🟡 0 · 예고 변이 42 = KILLED 42(아래 «예고 변이» · 🔴 하나뿐 9) · 동등 5(«🔵 참고»).
> 드라이런: ✅ 2026-12-01 ~ 02(통합 담당 · 🔴 **드라이런 · 시제품 코드 커밋 0 · 푸시 0** — 깨끗한 worktree 의 작업 트리에서만 · 정적 묶음과 사전검사는 임시 인덱스 · 임시 객체 폴더로 만든 **트리**를 `origin/main...HEAD` 자리에 넣어 돌림) — **1회차 = 콜드 리드**(밑동 `ea89531e` · 카드만 읽은 한 사람이 단계 1 ~ 10 · 제출 글 · 사전검사 ② 까지): lib «29 1» · 새 테스트 «+21» · 전체 +511 → +532(기존 511 무수정) · 0단계 줄 16 전부 «:1» · 정적 125/12/18 · 해시 일치 · 사전검사 ① ② 🔴 0 🟡 0 · N7 전부 일치 · **막힘 1 = N5 ⓑ**(T03 과 T20 줄이 같은 글자라 «줄 수 세기»가 2 · 2 대신 3 · 5 — 머리 줄과 짝으로 보는 정규식으로 바꿈 · 둘째 줄을 빼면 0) · 헷갈림 8 반영(명령 한 줄에 하나 · 따로 도는 두 검사 줄 · 덩어리 A 끝 빈 줄과 줄 수 확인 · ③ 복사 상자 · `<N>` 숫자만 · 단계 9 요약 · 머리 기호) · 그 뒤 예고 변이에서 시험이 모자라 살아남은 둘 때문에 KP-13 · KP-14 를 더함(+21 → +23) · **2회차 = 기계**(밑동 `d678235f` · 고친 카드에서 상자와 명령을 기계로 꺼냄): 상자를 깨끗한 나무에 적용 = 시제품과 바이트 같음 · 새 테스트 «+23» · 전체 «+534» · PNG 100 바이트 그대로 · dart format 0 changed · analyze 0 · domain_contracts «+756 ~30» · check_boundaries 실패 0 · check_labels apps 227(main 원래 🔴 · ui_shell 0) · 0단계 줄 16 «:1» · 반대 줄 출력 0 · 정적 125/12/18(해시 일치) · 사전검사 ① 🔴 0 🟡 0 · 제출 글(카드 상자로 만든 것) N1 · N5 · N7 · N9 · N10 · N6 · N8 전부 기대 · ⓡ · ⓗ 둘째 줄을 뺀 사본 = 0 · 사전검사 ② 🔴 0 🟡 0 → **막힘 0**. 🔵 2회차는 사람이 다시 읽은 것이 아니다(고친 자리를 기계로 확인) · 커밋 · 푸시 단계와 `melos` 네 줄은 드라이런에서 돌리지 않음(패키지별로 대신).
> 🔴 **보내는 차례 — `R16g`(M8 «계획» 탭 · 라벨 37 → 41 · PNG 100 → 102 · 시작 기준 +19)보다 먼저** — 이 카드의 «정확히 N»(라벨 37 · PNG 100 · 정적 T13 · T27)과 시작 511 은 R16g 앞의 수다 · R16g 가 먼저 병합되면 통합 담당이 라벨 · PNG · 시작 기준을 **다시 잰 뒤에만** 보낸다 · `R12e`(M7 `ui_analytics`)와는 서로 무관(어느 차례든 된다) · 고치는 파일 겹침 0(13 §8 R320).
> 프롬프트 = `prompt_M8.md`(v2 183줄 · «이긴다» 13항이 범위·낡은 줄을 덮음 · 재조립 0). 🔴 Bob **새 대화** 전제.

## 0. 한 줄 목적

O-04 온보딩 마무리에서 ② 서약 칸이 저장되어 단계가 통과해도 «서약 첫 판을 저장했습니다.» 결과 문장과 방금 쓴 세 줄이 화면을 떠날 때까지 그 자리에 남게 한다 — 이 화면에서 통과한 서약 슬롯 하나만 같은 자리·같은 키에 그대로 두고(③④⑤ 는 지금처럼 빠짐), 기존 lib 1파일 29줄과 새 테스트 파일 하나로 01 §8 미결 265 ⓐ 를 닫는다.

## 1. 어디에 보내나

**IBM Bob** — 작업 공간 `C:\Work\Bob\AutoAlphaQuant` · **새 브랜치 `ui/m8-o04-kept-slot`**(base = 최신 `origin/main` · `--no-track`) · PR 제목 = «[M8] O-04 서약 칸 결과 문장(R16f)».

## 2. 보내기 전에 발주자가 할 것 🔴

1. **이 파일이 `send/` 바로 아래에 있고 머리 첫 줄(3행 — «>» 로 시작하는 첫 줄)이 ▶ 일 때만 보냅니다** — 「푸시해」 뒤 이 줄이 `origin/main` 에 있으면 조건은 풀린 것입니다(배지 규칙).
2. 🔴 **Bob 폴더 `git status --short` 가 비었는지 먼저 봅니다(C4r7b-3)** — `C:\Work\Bob\AutoAlphaQuant` 에서 `git status --short` 를 돌려 출력이 없으면 보냅니다 · 남은 미커밋이 있으면 지우거나 커밋하지 말고 **Claude 에게 묻습니다**. 🔴 **지금 Bob 폴더는 앞 카드 가지 `ui/m8-h01-hold-banner`(`8f681f8a` · R16e · 병합됨 · 원격 가지는 지워짐 · 2026-12-02 조립 실측 · 작업 트리 빈)** — 그대로 둡니다(손으로 `git checkout main` 하지 않습니다 — `main` 은 다른 worktree(`C:\Work\AAQ-claude`)에 체크아웃돼 있어 거부됩니다 · 앞 가지도 지우지 않습니다). 카드 0단계 셋째 줄 `git fetch origin --prune` 뒤 넷째 줄 `git checkout --no-track -b ui/m8-o04-kept-slot origin/main` 이 **최신 `main` 에서 새 가지를 파 옮깁니다**. 출력이 그 꼴이 아니면 Bob 이 멈추고 채팅으로 냅니다 — 그 출력을 Claude 에게 보냅니다.
3. Bob 에 앞 카드를 한 대화가 있으면 이어 쓰지 않고 **새 대화(new task)** 로 시작합니다(멈춘 대화는 **강제 중지**).
4. 패킷은 **GitHub `main`** 에서 엽니다 — <https://github.com/billybeom/AutoAlphaQuant/blob/main/docs/ai-context/send/R16f-Bob-O04P.md> · 로컬 사본 = 통합 담당이 「푸시해」 뒤 발송 안내 때 확인한 절대 경로로 알립니다(🔴 `C:\Work\AAQ-claude\` 와 Bob 폴더의 사본은 옛 판입니다 — Bob 폴더는 R16e 가지라 이 파일이 없습니다).
5. 붙여넣을 것은 «3» 본문 **전부** — ````text 다음 줄(«R16f-Bob-O04P — 범위»)부터 닫는 ```` 직전 줄(«(+ flutter test 한 줄 …)»)까지 · 바깥 울타리 = 백틱 네 개 · 고치지 않습니다.
6. 🔴 **파일 이름 주의** — 끝난 `_완료/R15c-Bob-O04.md`(같은 화면의 앞 카드) · `_완료/R16e-Bob-H01HL.md` · `_완료/R16d-Bob-S01KS.md` 를 붙여넣지 않습니다 · 🔴 헷갈림 주의: **R16f**(이 카드 · Bob · `ui_shell` O-04) ↔ **R16g**(M8 «계획» 탭 · 01 §8 미결 299 · 초안만 — 아직 카드 아님) ↔ **미결 265 ⓒ**(M5-1 발동 접수증 · Claude · `ui_safety` — Bob 에게 보내지 않습니다).
7. 🔴 **쓰기 단계(C4r7a-8 · C4r7b-4 · C4r7c-5)** — Bob 은 본문 «■ 쓰기 단계» 10 답(1 ~ 10)을 **한 답에 한 단계**씩 하고, 단계 끝마다 채팅에 «R16f 단계 N 끝» 한 줄만 냅니다(단계 1 만 «— 시작 기준 +N» 꼬리). 그 한 줄을 받으면 **«계속» 한 낱말만** 보냅니다(다른 글 0 · 9번 안팎). Bob 이 한 단계 안에서 길이 한도로 멈추면 «그 단계를 반으로 나눠 이어서» 한 줄을 보냅니다(Bob 은 «R16f 단계 Na 끝» · «R16f 단계 Nb 끝» 꼴로 잇습니다). 🔵 단계 6 · 10 은 일이 많아 Bob 이 묻지 않고 둘로 나눌 수 있습니다(«R16f 단계 6-1 끝» · «R16f 단계 6-2 끝» · «R16f 단계 10-1 끝» — 그 줄에도 «계속» 한 낱말).
8. 🔴 **받는 법(C4r5a-1 · R16e 와 같은 꼴)** — Bob 은 보고 글 전문을 채팅에 내지 않고 `$env:TEMP\R16f-Bob-O04P_submit.md`(UTF-8 **BOM 없이** · 줄 끝 LF — C4r14b-5 · C4O-2 · C4Q-3)에 **세 번 나눠**(단계 8 = ① · 9 = ② · 10 = ③~⑤) 저장한 뒤 사전검사 ② 를 한 번 돌리고, 채팅에는 두 줄(«…저장했음: <경로>» · 사전검사 ② 끝 줄 한 줄)만 냅니다. 받은 뒤에는 아래 «4» 대로 **그 파일을 열어** 통째로 붙여 넣습니다. 보고 글의 수 세 자리(② «ⓡ = T20 출력:» · «ⓗ = T21 출력:» 다음 줄 · ② 끝 check:labels 줄의 apps 수)는 Bob 이 손으로 적지 않고 **명령이 채웁니다**(C4r9a-1 · -2).
9. 🔵 Bob 의 이전 창은 닫은 뒤 새 대화를 엽니다 — 그 창이 띄운 `flutter_tester` 는 창과 함께 끝납니다. 작업 관리자 등에서 `flutter_tester` 를 직접 끝내지 마세요(다른 세션 것도 있습니다 · C4r5a-9 ⑥).

## 3. 붙여넣을 본문 — ````text 다음 줄(«R16f-Bob-O04P — 범위»)부터 닫는 ```` 직전 줄(«(+ flutter test 한 줄 …)»)까지 그대로

---

````text
R16f-Bob-O04P — 범위: M8 O-04 온보딩 마무리 — ② 서약 칸이 통과한 뒤에도 그 칸(결과 문장·서약 세 줄)을 화면을 떠날 때까지 같은 자리·같은 키에 그대로 둔다 · 기존 lib/src/onboarding/onboarding_finish.dart 한 파일(+29 / −1) + 새 테스트 파일 test/onboarding_finish_kept_test.dart 하나.
🔴 남기는 것은 서약 칸 하나 — OnboardingSlotIds.pledgeWrite 만 · 생체(biometricSign)·셀프테스트(selftestRun)·복구 카드(recoveryChecksum) 칸은 통과하면 지금처럼 빠진다(그 칸들은 끝난 뒤에도 버튼·입력 칸이 살아 있다 — 남기면 생체를 또 묻고 · 원장 기록이 더 생기고 · 복구 코드 입력 칸이 다시 선다 — 정적 T06 · T12 · KP-02).
🔴 같은 자리·같은 키·같은 위젯 나무 — 남긴 칸도 ValueKey<String>('o04-slot-$index') 의 Padding 안 place(slot) 하나 · 키를 바꾸거나 · 다른 위젯으로 한 겹 감싸거나 · 다른 자리에 따로 그리면 칸의 State(결과 문장)가 새로 만들어져 고침이 헛일이 된다(정적 T19 · T30 · KP-01) · 셸은 결과 글자를 들지도 읽지도 않는다.
🔴 이 화면에서 통과했을 때만 — 앞 VM 에 슬롯이 있었고 ∧ 뒤 VM 에 슬롯이 없고 ∧ 뒤 상태 = StepState.verified 일 때 적는다 · 슬롯이 다시 서거나 통과가 풀리면 걷는다 · 들어올 때 이미 통과 = 칸 0 · 떠나면 사라진다(저장 0 · static 0).
🔴 기존 테스트·PNG 100·라벨·배럴·주입·계약·엔진·apps·다른 ui_* 무변경 — 기존 O-04 테스트(onboarding_finish_test 25 · 골든 o04_*)는 손대지 않고 그대로 통과해야 한다 · 새 PNG 0.
하지 않는 것: 결과 글자를 셸이 그리기 · 새 라벨·아이콘·버튼 · 확인 대화 · 스크롤(Scrollable.ensureVisible — 서약 칸이 스스로 한다) · setState 더하기 · 새 Provider·주입·구독 파일 · shell_fakes.dart 수정 · domain_contracts·pubspec·ui_safety·apps 수정 · 단계 차례 숫자(1 · 2 …)로 고르기.
🔴 이 카드가 docs/ai-context/prompt_M8.md 보다 이깁니다(아래 13항) — 0단계 확인 뒤 prompt_M8.md 를 처음부터 끝까지 한 번 읽는다(M8 모듈 규칙 전문 · 이 카드와 다른 줄은 아래 13항이 덮는다).
🔴 이 카드는 아래 «■ 쓰기 단계» 10 답(1 ~ 10)을 한 답에 한 단계씩 한다 — 단계 끝 채팅 = «R16f 단계 N 끝» 한 줄뿐(설명·요약·코드 붙이기 0 · 단계 1 만 «— 시작 기준 +N» 꼬리) · 발주자가 «계속» 이라고 하면 다음 단계.
🔵 괄호 안 꼬리표(C4r…·C4…·K…·카드 이름·«1회차» 류)는 출처 표시입니다 — 따로 찾아 읽지 않아도 되고, 지킬 규칙은 그 문장에 다 적혀 있습니다(ⓡ·ⓗ·N1~N10·T01~T30·KP-NN·단계 이름은 이 본문 안에서 정의됩니다).

■ 0단계 — 대상 확인 (새 대화라면 아무것도 읽기 전에 이것부터 · = 쓰기 단계 1)
이 카드는 R15c(O-04 첫 판 · 병합됨)도 R16a~R16e(병합됨)도 아닙니다 — M8 O-04 마무리의 ② 서약 칸 하나를 남기는 작은 고침입니다. 앞 카드의 브랜치(ui/m6-* · ui/m7-* · ui/m8-* · ui/m9-*)는 건드리지 않습니다(로컬 삭제도 안 함).
지금 코드에는 이 고침이 없습니다(ui_shell 의 _kept 0) — 변경 0건 커밋·«이미 돼 있다» 보고 = 실패(멈추고 알림).
  git branch --show-current     ← 지금은 ui/m8-h01-hold-banner(R16e · 2026-12-02 조립 실측) 일 것입니다 — ui/m6-*·ui/m7-*·ui/m8-*·ui/m9-* 가지여도, 출력이 없어도(분리 HEAD) 멈추지 않음
  git status --short            ← 비어 있어야 합니다. 아니면 멈추고 출력을 채팅으로(커밋·stash·reset 금지)
  git fetch origin --prune      ← 원격에서 지워진 가지 표시가 정리된다(«[deleted]» 줄이 나와도 정상)
  git checkout --no-track -b ui/m8-o04-kept-slot origin/main      ← 🔴 최신 main 에서 새 가지로 옮긴다 · git checkout main 금지(다른 worktree 에 체크아웃돼 있어 거부) · 끝에 git branch --show-current ← «ui/m8-o04-kept-slot» 한 줄(아니면 멈추고 채팅으로)
  git grep -c "contractVersion = '1.45.0'" -- packages/domain_contracts/lib/src/contract_version.dart   ← «…contract_version.dart:1»(2026-12-02 조립 실측 · 🔵 출력이 없으면(계약 판이 1.46.0+ 로 오른 뜻 — 계약 창 셋이 열려 있었다) 멈추지 말고 제출 글 ① 끝(커밋 목록 코드 블록 뒤)에 «계약 줄 출력 없음 — 아래 이름 줄 전부 기대대로» 한 줄 · 이 카드 몫 이름이 그대로인지 아래 줄들이 본다)
  git grep -c -F "static const String pledgeWrite = 'PLEDGE_WRITE';" -- packages/domain_contracts/lib/src/labels/onboarding_codes.dart   ← «…onboarding_codes.dart:1»(남길 이름 하나 · 읽기만)
  git grep -c -F "    String? slotId," -- packages/domain_contracts/lib/src/dto/onboarding.dart   ← «…onboarding.dart:1»(단계의 슬롯 칸 · 읽기만)
  git grep -c -F "  ActionResult? _result;" -- packages/ui_shell/lib/src/onboarding/onboarding_finish.dart   ← «…onboarding_finish.dart:1»((가) 를 이 줄 뒤에)
  git grep -c -F "    final AsyncValue<OnboardingFinishVm> finish = ref.watch(_finishProvider);" -- packages/ui_shell/lib/src/onboarding/onboarding_finish.dart   ← «…:1»((나) 를 이 줄 앞에)
  git grep -c -F "            stage: st," -- packages/ui_shell/lib/src/onboarding/onboarding_finish.dart   ← «…:1»((다) 를 이 줄 뒤에)
  git grep -c -F "    required this.stage," -- packages/ui_shell/lib/src/onboarding/onboarding_finish.dart   ← «…:1»((라) 를 이 줄 뒤에)
  git grep -c -F "  final OnboardingFinishStage stage;" -- packages/ui_shell/lib/src/onboarding/onboarding_finish.dart   ← «…:1»((마) 를 이 줄 뒤에)
  git grep -c -F "    final String? slot = stage.slotId;" -- packages/ui_shell/lib/src/onboarding/onboarding_finish.dart   ← «…:1»((바) 가 이 줄을 바꾼다 — 지우는 줄은 이것 하나)
  git grep -c -F "ValueKey<String>('o04-slot-" -- packages/ui_shell/lib/src/onboarding/onboarding_finish.dart   ← «…:1»(슬롯 키 — 그대로)
  git grep -c "class FakeShellFinishRepository" -- packages/ui_shell/test/shell_fakes.dart   ← «…shell_fakes.dart:1»(재사용 · 무수정)
  git grep -c -F "List<Override> finishOverrides({" -- packages/ui_shell/test/shell_fakes.dart   ← «…shell_fakes.dart:1»(재사용)
  git grep -c -F "List<String> stageTexts(OnboardingFinishStage s)" -- packages/ui_shell/test/shell_fakes.dart   ← «…shell_fakes.dart:1»(재사용)
  git grep -c -F "List<String?> shownTexts(WidgetTester tester, Finder of)" -- packages/ui_shell/test/shell_fakes.dart   ← «…shell_fakes.dart:1»(재사용)
  git grep -c "class RecordingLinkOpener implements AppLinkOpener" -- packages/domain_contracts/lib/testing.dart   ← «…testing.dart:1»(재사용 · 읽기만)
  git grep -c "07 v2" -- docs/ai-context/prompt_M8.md   ← «…prompt_M8.md:1»(판 v2 머리 줄 · 아래 줄 번호가 이 판 기준 · 없으면 멈춤 · 검색어 = ASCII)
  ls docs/ai-context/send/R16f-Bob-O04P.md   ← 보여야 올바른 기준(이 카드가 main 의 send/ 에 있다)
  ls docs/ai-context/inbox/O04P_questions.md   ← 보여야 함(빈 표가 이미 있다 — 새로 만들지 않는다)
  ls packages/ui_shell/test/onboarding_finish_test.dart   ← 보여야 함(R15c 테스트 · 읽기만 · 고치지 않는다)
  ls packages/ui_shell/test/golden/goldens/o04_auto_light.png   ← 보여야 함(R15c PNG · 읽기만 · 다시 찍지 않는다)
  반대(출력 없어야 함): git grep -nE "_kept|_keepable|OnboardingSlotIds" -- packages/ui_shell/lib   ← 출력 없음이 정상(종료 코드 1 도 정상)
  반대(없어야 함): ls packages/ui_shell/test/onboarding_finish_kept_test.dart   ← «찾을 수 없음» 오류가 정상(파일이 보이면 멈추고 채팅으로)
  melos.bat bootstrap → melos.bat run build:gen → cd packages/ui_shell → flutter test ← 시작 기준 «+511: All tests passed!»(2026-12-02 조립 실측 · 줄 머리 시각은 실행마다 다름 · 끝 줄의 수를 «시작 기준 N» 으로 · 다르면 제출 글 ① 끝에 «까닭: …» 한 줄(확인한 사실만 · 모르면 `까닭 미상`) · 실패가 있으면 멈추고 끝 20줄을 채팅으로) → cd ../..
  → 채팅 «R16f 단계 1 끝 — 시작 기준 +N» 한 줄(N = 위 끝 줄 수)

■ 계약 v1.45 이름표 — R16f 몫(0단계가 확인한 것 · 🔴 코드가 정본 — 아래와 다르면 멈추고 질문 파일에)
  dto/onboarding.dart  OnboardingFinishVm { headline · stages: List<OnboardingFinishStage>(6) · doneLabel: String? · checks } · OnboardingFinishStage { title · state: StepState · gate? · lines · expectationLine? · slotId: String?(열려 있을 때만 — 통과하면 엔진이 null 로 비운다) · link? · action? }
  labels/onboarding_codes.dart  OnboardingSlotIds.pledgeWrite(② 서약) · 🔴 lib 에서 쓰는 이름은 이것 하나(T06 정확히 1줄) · 테스트는 biometricSign · selftestRun · recoveryChecksum 도 쓴다(입력일 뿐)
  ui_shell lib/src/onboarding/onboarding_finish.dart  _finishProvider(O-04 읽기 모델 · 그대로) · _OnboardingFinishState(_busy · _failed · _result) · _StageBlock(단계 한 칸 — 슬롯 = Padding(key: o04-slot-$index, child: place(slot)))
  fixtures  m8/onboarding_finish_auto(6단계 · [1] = 서약 열림 slotId PLEDGE_WRITE) · m8/onboarding_finish_done(6단계 전부 통과 · doneLabel 있음) · 🔴 표본 값을 고치지 않는다(테스트는 stageAt 으로 단계 하나의 state·slotId 만 바꾼 사본을 쓴다)
  🔴 쓰지 않는 것(lib): setState(더하기) · Scrollable · Timer · Future(더하기) · DateTime · ShellLabels(더하기) · Text(더하기) · GlobalKey · KeepAlive · static final · 슬롯 이름 글자('PLEDGE_WRITE' 류) · 다른 슬롯 이름 · 단계 차례 숫자 · 새 Provider.

■ 자리 표 (하나 · 위치 무변경)
  O-04 OnboardingFinish ListView children: Padding(Key o04-headline) → 단계마다 _StageBlock(Padding Key o04-stage-$i) → 결과·완료·체크 줄(무변경)
  _StageBlock Column 차례(무변경): Row(아이콘 · 제목) → 게이트 → 글 줄 lines → expectationLine → 🔴 슬롯 Padding(Key o04-slot-$index · 값 = stage.slotId ?? kept) → 링크 버튼 → 동작 버튼
  🔴 슬롯 유무 = slot != null && place != null(지금 그대로 · 글자 무수정) · kept 는 _StageBlock 의 새 칸 하나(String? · 부모가 _kept[i] 를 준다).

■ 규칙 요약 (전문 = prompt_M8.md · 우선순위 = 코드 > 이 카드 > 01(계약 v1.45) > 04 §9-5 > prompt_M8 · 정본 = 이 카드의 글자 — 앞 카드를 찾지 않는다)
 1 고치는 곳 = packages/ui_shell + (질문이 있을 때만) inbox/O04P_questions.md. 고치는 lib = 하나뿐 — lib/src/onboarding/onboarding_finish.dart(아래 «■ 화면» (가)~(바) 글자 그대로 · 🔴 그 밖 줄 수정 0 · numstat «29 1» — 정적 T04 · 지운 줄 = (바) 의 한 줄 — T05).
   import 줄 더하기 0(필요한 이름은 domain_contracts · flutter_riverpod 로 이미 보인다 — 넣으면 analyze 중복).
   새 파일 = test/onboarding_finish_kept_test.dart 하나(가짜 칸 StateSlot · 도우미도 이 파일 안).
   고치면 반려: 그 밖 ui_shell 파일 전부 — 🔴 lib/ui_shell.dart(배럴 23) · lib/l10n/labels.dart(라벨 37) · lib/src/shell_providers.dart(주입 23) · lib/src/onboarding/ 의 다른 파일 · lib/src/common/** · lib/src/routing/** · 그 밖 lib ·
     기존 테스트 전부(🔴 test/onboarding_finish_test.dart · test/shell_fakes.dart · test/golden/** 포함) · 기존 PNG 100 · test/flutter_test_config.dart · pubspec.yaml · analysis_options.yaml · README.md · domain_contracts/** · ui_safety/** · apps/** · 다른 ui_*(정적 T18).
 2 값 = 엔진이 준 slotId 를 그대로 빌더에 넘긴다 — 남긴 것도 엔진이 조금 전에 준 그 이름이다 · 셸이 짓는 글자 0 · 정적 라벨 +0(T13 정확히 37) · 한국어 리터럴 0(T17) · 슬롯 이름 글자 0(T11).
 3 고르기 = 셋뿐 — 남길 수 있는 이름인가(_keepable · 하나) · 뒤에 슬롯이 없는가 · 뒤 상태가 StepState.verified 인가 · 단계 차례 숫자 · 제목 · 게이트 · 모드 · 결과 코드로 고르지 않는다(T10 · T22).
 4 걷기 = 뒤에 슬롯이 다시 있거나 통과가 아닐 때 그 단계 것만(_kept.remove(i)) — clear 0 · 목록이 다시 왔다고 · 마무리가 끝났다고 걷지 않는다(KP-07).
 5 듣기 = build 안 ref.listen 하나(같은 _finishProvider · 새 구독 파일 0) · setState 더하기 0(같은 값을 ref.watch 가 다시 그린다 — T10).
 6 주입 +0 · 새 Provider 0(T15 정확히 23) · 새 위젯 클래스 0 · 새 도우미 = _onFinish 하나.
 7 슬롯을 그리는 자리 = 지금 한 곳 그대로(T19 · T30 정확히 1) — 남긴 칸을 위한 둘째 자리·둘째 키·감싸는 위젯 0.
 8 기존 동작 무변경 — 앞 VM 이 없을 때(들어올 때)는 아무것도 적지 않으므로 기존 O-04 테스트·골든은 그대로 통과해야 한다 — 🔴 기존 테스트·PNG 를 고쳐서 맞추면 반려 사유 ②.
 9 안전 — 🔴 복구 코드·생체·셀프테스트 칸이 통과 뒤 화면에 남으면 안 된다(KP-02 세 경우) · 결과 글자·입력 글자를 셸이 읽거나 저장하지 않는다.
10 테스트 = 아래 «■ 테스트 최소 목록» 의 파일 글자 그대로(🔴 견본 = 파일 전문 — 바꿔 쓰기(단언 빼기 · 경우 빼기 · same 을 equals 로 · findsNothing 을 빼기) 금지 — 같은 뜻이라도 견본보다 약하면 반려 사유 ② · dart format 0 changed 기대(✅ 조립 시제품)) ·
   🔴 가짜 칸·도우미(StateSlot · stageAt · keptOf · pumpBody · show · tapSlot · slotAt · slotIn) = 견본 글자 그대로(블록 몸 · if · 셈 변수로 바꿔 쓰지 않는다 — C4r8a-9 · 🔴 결과 글자는 StateSlot 의 **State 에만** 둔다 — 위젯 칸이나 바깥 변수로 옮기면 «칸이 같은 State 로 남는가»를 못 본다) · 🔴 if 0(T25) · 경우 for 는 testWidgets 밖(C4r14b-1) · 경우 루프 꼴 = 이름 붙은 레코드(C4r9a-9 — for (final c in <({String name, …})>[…]) · 위치 레코드·분해 꼴 0) ·
   경우 이름 = 견본 글자 그대로(biometric · selftest · recovery · notStarted · inProgress · failed · expired · first · fourth · last — C4r9b-4) · 정상 상태 테스트마다 ⓡ = expect(find.text(ShellLabels.retry), findsNothing); 한 줄(KP-01 ~ KP-14 — T20 정확히 14) ·
   ⓗ = hasLength 1줄(KP-01 전제 — T21) · (전제) = 9줄(주석 정확히 `// pre` — T29 · 표본이 바뀌면 공허 통과 대신 먼저 실패한다) · «부재 쪽» 양성 기준점(C4r15c-1 — KP-03 · 08 · 09 = o04-stage-1 findsOneWidget · KP-14 = o04-stage-5 findsOneWidget · KP-12 = 다른 슬롯 findsOneWidget) ·
   C4r9b-1 · C4r7b-5 · C4r7a-1 · C4r15b-1 · C4r8a-4(누름·기다림·결과·실패·잠금·입력칸) = **R16f 해당 없음**(쓰기 0 · 새 버튼 0 — 탭은 가짜 칸의 글자를 바꾸는 것뿐 — 기록) ·
   테스트 이름 = 번호 + ASCII · C4r9a-5 — 새 테스트 파일은 **주석 포함 전부 ASCII**(정적 T23) · 🔴 반려 꼴: bool 칸 + if · nullable 흐름 칸 · c.name == 비교 · expect(a || b, isTrue) · 단언 없는 tester.takeException();(T28) · isNotNull 단언 · find.byType(X) 를 findsWidgets 로 세기 · 목록을 length 로만 보기.
11 골든 = **새 PNG 0** · --update-goldens 를 돌리지 않는다 · 🔴 기존 PNG 100 재생성 0(T26 0줄 · T27 정확히 100) · golden:approved 안 붙임.
12 도구 = melos.bat run format:fix(저장소 뿌리 · 안 되면 packages/ui_shell 에서 dart format .) → format·analyze(--fatal-infos)·test·test:contracts SUCCESS(«Some tests failed»·«FAILED» 0건을 눈으로 · 🔵 check:labels 예외 — 아래 줄) · 🔴 melos.bat run test 를 백그라운드·파이프로 돌리지 않는다(5분 넘게 출력이 없으면 끊고 패키지별 flutter test) ·
   melos.bat run test:contracts 도 5분 넘게 출력이 없으면 끊고 패키지별로 — melos.bat run check:boundaries · packages/domain_contracts 에서 dart test — 끊은 사실 한 줄(C4r16b-5 · 중첩 melos 라 같은 멈춤 꼴) ·
   🔵 check:labels 는 main 에서 이미 🔴(apps/app_operator_android 한글 리터럴 — 엔진·조립 레인 몫 · ui_shell 0줄 · 이 카드 무관) — test:contracts 가 그 단계에서 FAILED 로 끝나는 것은 멈춤 사유가 아니다(우회 = «■ 제출» ⓐ~ⓒ · [FAIL] 경로에 packages/ui_shell 가 있으면 그것은 이 카드 결함 — 고친다) ·
   🔴 C4r6c2-5 · C4r9a-2 — ② 끝에 check:labels 줄 **한 줄 필수** · apps 줄 수는 **Git Bash 경로로 check_labels.sh 를 따로 돌린 출력 파일을 세는 명령**이 채운다(제출 글에는 자리표시 <L_APPS> 를 쓰고 명령이 숫자로 바꾼다 · 🔴 손으로 세거나 화면에서 옮겨 적지 않는다) ·
     🔵 이 PC 의 PowerShell · cmd 에서 그냥 bash 라고 치면 WSL 이 돈다 — Git Bash 는 늘 경로로 부른다(& "C:\Program Files\Git\bin\bash.exe" …) ·
   패키지 테스트는 packages/ui_shell 에서 flutter test 직접 · directives_ordering · strict-raw-types·strict-inference · prefer_final_locals · unnecessary_lambdas.
13 C-4 이름 함정 — 식별자 이름에 amount·price·pnl·commission·tax·cash·pct·ratio·cagr·size·count·total 이 (부분 문자열로도) 들고 바로 옆에 + * / 가 오면 계약 테스트가 실패한다(이 카드 lib 에 산술 0).
14 모르는 것은 질문 파일에 · UI 자리표시자 글자 금지 · 실키·URL·토큰·기기 식별자 0 · PR·라벨·병합은 통합 담당.
15 주석 — 고친 lib 의 주석 = «■ 화면» (가) 글자 안의 두 줄뿐(numstat 이 «29 1» 로 못박는다) · 새 테스트 파일 = 견본 글자의 영어 ASCII 주석 그대로.
🔴 보고 규칙(strict 나눔 — 통합 담당 공통 조문 · 아래 글자가 전부) — 반려 사유 ① 보고 **표기만**의 결함 = 반려 아님(통합 담당이 PR 본문 정정) · 반려 사유 ② **코드·테스트 결함**과 **거짓 주장** = **반려** · 반려 사유 ③ «예고 변이» 하나라도 통과 = **반려**(«🔵 참고» 줄의 변이 = 기록만 · ③ 밖) · 카드 구멍 = 반려 근거 아님.
   C4r6b-8 — 최소 목록의 **굵은 단언 하나라도 빠짐 = 반려 사유 ② + ③** → «■ 제출» N7 의 줄마다 기대 수와 대조한 뒤에만 낸다 · 🔴 기존 테스트·골든 파일 수정 = 반려 사유 ②(T18).
   C4r6c2-10 — 카드가 «그대로» 라고 적은 견본(코드 글자 — «■ 화면» lib 글자 · 테스트 파일 전문)을 같은 뜻으로라도 바꿔 쓰면 반려 사유 ② — 견본보다 약하면 반려 · C4r8a-9 — 가짜(StateSlot · 도우미)를 블록 몸 · if · 셈 변수로 바꿔 쓰면 반려 사유 ② — 실효 0 이어도.
   C4r9a-1 · -2 — 보고 글의 수 · 출력 줄은 **명령 출력을 파일로 떠서 기계로** 채운다(② «ⓡ = T20 출력:» · «ⓗ = T21 출력:» 다음 줄 = 정적 출력 파일의 «## T20» · «## T21» 다음 줄을 명령으로 덧붙임 · ② 끝 check:labels 의 apps 수 = 명령이 <L_APPS> 를 바꿔 넣음) — 손으로 옮긴 줄 하나 · 손으로 적은 수 하나가 실제와 다르면 실효 0 이어도 반려 사유 ② 거짓 주장.
   채팅 보고에는 코드·파일에 실제로 있는 것만 · 정적 T20 · T21 · T29 출력을 카드 «줄의 뜻과 기대» 의 수와 대조한 뒤 붙인다(C4r16b-1 — N5) · 골든 표 = 없음(새 PNG 0 — PNG 를 열지 않는다) ·
     드라이런 기대 🟡 = **0**(사전검사 ②(보고 글 검사) 기대 = 🔴 0 · 🟡 0 — 골든 옵션이 없어 R3 · G1 이 돌지 않는다) ·
   🔴 PR 본문은 통합 담당이 바꾼다(Bob 은 PR 을 만들지 않는다 · 제출 글은 저장 파일로) · 🔵 이 카드에는 «S05 결과:» 상자가 없다(링크 0 · 정적 T 에 S05 자리 없음) · 수는 손으로 세지 않고 명령 출력을 붙인다 ·
   자체 점검 ② = «■ 제출» ② 의 복사 상자(= prompt_M8.md 173~182행 10항) 그대로 + [x] 와 괄호만([—] 금지) · ③ = 위젯·Key 이름 나열(요약어 금지 · 상태 이름을 감싼 «» 까지 견본 글자 그대로 — C4r15a-1 · C4r16a-5) · «테스트 파일별:» 줄 = 끝 줄 그대로(파일 이름 접두 0 — C4r16a-6) ·
   저장 파일·붙인 출력에 깨진 글자 0 · CR 0 · 코드 울타리 = 백틱 세 개 · 빈 코드 블록 0(C4r8a-6 — N10 · C4O-2 · C4Q-2 · C4Q-3 — N6 · N8) · 질문 파일에 추측 행으로 카드 이행 내역을 적지 않는다.

■ 프롬프트보다 이 카드가 이긴다 — 13항 (prompt_M8.md 183줄 판 v2)
 ① 2행·119행 «범위 S-01» → 이 카드 = O-04 마무리의 ② 서약 칸 하나 · 다른 화면 0
 ② 113~118행 범위 목록 → 이 카드 = O-04 의 작은 고침 · 나머지(S · H · N · D · W · B · R · V · O-00~O-03) = 병합됨 — 고치지 않는다
 ③ 12~14행 의존 → 그대로 · 새 import 0(T16 · T18 pubspec)
 ④ 15~19행 «라우터·플랫폼 가드는 셸 한 곳» → 해당 없음(라우트·플랫폼 분기 0)
 ⑤ 20~23행 시계 → 해당 없음(시계·asOf 0)
 ⑥ 24~31행 재계산 → 산술 0(판정 = 슬롯 유무 · 통과 상태 · 이름 하나)
 ⑦ 32~38행 문구 → 라벨 +0 · 셸 글자 0(T13 · T17 · KP-01)
 ⑧ 41~47행 «안전 화면 … 렌더·복제·요약 금지 · 딥링크와 삽입 자리만» → 그대로 지킨다 — 서약 칸은 여전히 삽입 자리다(위젯 = 조립 앱 슬롯 빌더 · 셸은 이름만 넘긴다) · 그 안을 그리거나 읽지 않는다
 ⑨ 87~99행 제출 → ■ 제출(저장 파일 세 번 나눠 쓰기 · 채팅 두 줄 · 사전검사 두 번 · ⓡ · ⓗ 둘째 줄 · check:labels 수 = 명령)
 ⑩ 100~105행 골든 → 새 PNG 0 · 기존 100 재생성 0(표본 = 들어올 때 앞 VM 없음 → 지금과 같은 그림)
 ⑪ 106~111행 질문 파일 → inbox/O04P_questions.md(조립 커밋이 만든 빈 표 · 새 파일 금지 · 질문이 없으면 건드리지 않는다)
 ⑫ 127~128행 브랜치·PR → ui/m8-o04-kept-slot · «[M8] O-04 서약 칸 결과 문장(R16f)»
 ⑬ 145~152행 온보딩(«통과 판정·다음 단계 해제 = 엔진» · «건너뛰기 발명 금지») → 그대로 — 남긴 칸은 통과한 단계의 칸이라 다음 단계를 열거나 닫지 않는다 · 172~182행 자체 점검 → ■ 제출 ② 상자 + 괄호(🔴 8 · 9 · 10번 = 이 카드 범위 안)

■ 화면 — lib 글자(🔴 이 글자 그대로 · dart format 0 changed 기대 — ✅ 조립 시제품) · 파일 = lib/src/onboarding/onboarding_finish.dart 하나 · 여섯 자리:
 (가) _OnboardingFinishState 안 — 기존 줄 «  ActionResult? _result;» 와 그 뒤 빈 줄 **다음**(= «  Future<void> _run(SettingsActions a, OnboardingAction v) async {» 바로 **앞**)에 아래 18줄(마지막 줄 = 빈 줄):
      ┌── (가) 복사 시작(다음 줄부터 · 18줄 · 마지막 줄 = 빈 줄)
  /// 이 화면에서 통과한 슬롯(단계 차례 → 슬롯 이름) — 통과한 뒤에도 그 칸을 그대로 그린다(01 §8 미결 265).
  final Map<int, String> _kept = <int, String>{};

  /// 남길 수 있는 슬롯 — 끝난 모습에 버튼 · 입력 칸이 없는 칸만.
  static const Set<String> _keepable = <String>{OnboardingSlotIds.pledgeWrite};

  void _onFinish(OnboardingFinishVm? before, OnboardingFinishVm? after) {
    if (before == null || after == null) return;
    for (final (int i, OnboardingFinishStage a) in after.stages.indexed) {
      if (a.slotId != null || a.state != StepState.verified) {
        _kept.remove(i);
      } else if (before.stages.elementAtOrNull(i)?.slotId case final String s
          when _keepable.contains(s)) {
        _kept[i] = s;
      }
    }
  }

      └── (가) 복사 끝(이 줄 앞까지)
 (나) build 안 — 기존 줄 «    final AsyncValue<OnboardingFinishVm> finish = ref.watch(_finishProvider);» 바로 **앞**에 아래 7줄:
      ┌── (나) 복사 시작(다음 줄부터 · 7줄)
    ref.listen(
      _finishProvider,
      (
        AsyncValue<OnboardingFinishVm>? before,
        AsyncValue<OnboardingFinishVm> after,
      ) => _onFinish(before?.valueOrNull, after.valueOrNull),
    );
      └── (나) 복사 끝(이 줄 앞까지)
 (다) build 의 _StageBlock( 인자 — 기존 줄 «            stage: st,» 바로 **뒤**에 한 줄:
      ┌── (다) 복사 시작(다음 줄부터 · 1줄)
            kept: _kept[i],
      └── (다) 복사 끝(이 줄 앞까지)
 (라) _StageBlock 생성자 — 기존 줄 «    required this.stage,» 바로 **뒤**에 한 줄:
      ┌── (라) 복사 시작(다음 줄부터 · 1줄)
    required this.kept,
      └── (라) 복사 끝(이 줄 앞까지)
 (마) _StageBlock 칸 — 기존 줄 «  final OnboardingFinishStage stage;» 바로 **뒤**에 한 줄:
      ┌── (마) 복사 시작(다음 줄부터 · 1줄)
  final String? kept;
      └── (마) 복사 끝(이 줄 앞까지)
 (바) _StageBlock.build — 기존 줄 «    final String? slot = stage.slotId;» 를 아래 한 줄로 **바꾼다**(지우는 줄은 이것 하나):
      ┌── (바) 복사 시작(다음 줄부터 · 1줄)
    final String? slot = stage.slotId ?? kept;
      └── (바) 복사 끝(이 줄 앞까지)
 🔴 들여쓰기 = 위 글자 그대로(dart format 이 고치지 않는 꼴 — ✅ 조립 시제품 0 changed) · numstat = «29 1»(T04) · 지운 줄 1(T05) · 🔵 _kept 를 읽는 곳 = 부모 build 의 (다) 한 곳 · _StageBlock 은 받은 kept 만 본다.
■ Key 표 — 새 Key 0(T19 «o04-slot-» 정확히 1줄 · 남긴 칸도 그 키).
■ 할 일 — (1) «[M8] R16f (1) O-04 통과한 서약 칸 남기기» = (가) ~ (바) — lib 1파일 · (2) «[M8] R16f (2) 남긴 칸 테스트» = onboarding_finish_kept_test.dart · 커밋 제목 = 내용(C4r15c-3) · (3) = 질문 행을 쓴 때만 «[M8] R16f (3) 질문»(질문이 없으면 커밋 둘로 끝 — 빈 커밋 0) ·
   (2) 커밋 전에 git add <그 파일> 뒤 «정적 묶음» 미리 돌리기(git add 전이면 새 테스트 파일을 git grep 이 못 봐 «통과» 처럼 보인다 · 이 카드는 lib 커밋 (1) 이 먼저라 미리 돌린 출력 = 마지막 출력과 같다 — 125줄 · EXIT:1 12 · EXIT:0 18) ·
   커밋 꼴(C4r6a-7 · C4r6b-5) — 고칠 때마다 새 커밋 (3)·(4)… · 제목 = 그 커밋 몫 + 까닭 낱말 = 실제 출처(«정적 Txx» · «사전검사 Tx» · «analyze <lint>» — 예: «[M8] R16f (3) 정적 T10 더한 lib 줄 낱말 빼기») · amend 금지 · C4r8a-7 — 정적 Txx 를 맞추려 lib 를 고치면 그 커밋은 따로 (n) «정적 Txx» — 테스트 커밋에 섞지 않는다 · 번호는 커밋마다 하나씩 늘린다.
■ 쓰기 단계 — C4r7a-8 · C4r7b-4 · C4r7c-5(이 카드 = 테스트 파일 391줄 · lib +29 — 답 길이 한도 예방과 제출 글 세 번 나눠 쓰기를 위해 R16e 꼴을 쓴다) · 🔴 한 답 = 한 단계 · 단계 끝 채팅 = «R16f 단계 N 끝» 한 줄뿐(단계 1 만 «— 시작 기준 +N» 꼬리) · 발주자가 «계속» 이라고 하면 다음 단계 · 단계 = 10 답 ·
   🔴 파일은 덩어리마다 ≤ 250줄로 쓴다 — 첫 덩어리 = 새 파일로 쓰기 · 다음 덩어리 = 그 파일 **끝에 덧붙이기**(편집기 도구의 «끝에 넣기» · 앞 덩어리를 다시 쓰거나 고치지 않는다) · 그래도 넘을 것 같으면 그 단계를 테스트 사이에서 둘로 나눠 «R16f 단계 Na 끝» · «R16f 단계 Nb 끝» ·
   🔴 단계 3 ~ 4 동안(테스트 파일이 닫히기 전 — 4 가 main() 을 닫는다)에는 format·analyze·test 를 돌리지 않는다 · 도는 순서(차례 그대로 · 건너뛰기 0):
   단계 1 = 위 «■ 0단계» 전부(시작 기준 N) → «R16f 단계 1 끝 — 시작 기준 +N»
   단계 2 = docs/ai-context/prompt_M8.md 를 처음부터 끝까지 읽기 + «■ 화면» (가) ~ (바) 를 글자 그대로 → packages/ui_shell 에서 dart format lib(0 changed 기대) → flutter analyze(끝 줄 «No issues found!») → flutter test(옵션 없이 · 🔴 끝 줄 = 시작 기준 N 그대로 «+N: All tests passed!» — 기존 테스트가 하나라도 깨지면 고칠 곳은 이 카드 lib 글자다 · 기존 테스트·PNG 를 고치지 않는다 · 멈추고 끝 20줄을 채팅으로) → git add lib/src/onboarding/onboarding_finish.dart → 커밋 (1) → «R16f 단계 2 끝»
   단계 3 = test/onboarding_finish_kept_test.dart 첫 덩어리(새 파일 · 아래 «■ 테스트 최소 목록» 덩어리 A — 머리 주석 · import · 가짜 칸 · 도우미 · void main() { · KP-01 ~ KP-04 · 207줄) → «R16f 단계 3 끝»
   단계 4 = 덧붙이기: 덩어리 B(KP-05 ~ KP-14 + main() 을 닫는 } 한 줄 · 184줄) → «R16f 단계 4 끝»
   단계 5 = (Get-Content test/onboarding_finish_kept_test.dart).Count(← 391 — 다르면 덩어리 사이 빈 줄이나 빠진 줄을 찾는다) → dart format test(0 changed 기대) → flutter analyze(packages/ui_shell · 끝 줄 «No issues found!» — info 하나라도 나오면 고친다) → flutter test test/onboarding_finish_kept_test.dart(끝 «+23: All tests passed!» · 실패면 고친다) → git add test/onboarding_finish_kept_test.dart → «정적 묶음» 미리 돌리기 → cd ../..(저장소 뿌리) → melos.bat run format:fix → git status --short(← «A  packages/ui_shell/test/onboarding_finish_kept_test.dart» 한 줄 — 그 밖 경로가 보이면 커밋하지 말고 멈추고 채팅으로) → 커밋 (2) → (질문이 있으면 O04P_questions.md 에 행을 더해 커밋 (3)) → «R16f 단계 5 끝»
   단계 6 = «■ 제출» 명령 줄 앞쪽(flutter test 둘 → 출력 파일 r16f_t_kp · r16f_t_all · check_boundaries · melos 네 줄 · 따로 도는 두 검사(check:boundaries · domain_contracts dart test) · check_labels 직접) → «R16f 단계 6 끝»(🔵 길면 묻지 않고 둘로 — 6-1 = flutter test 둘 · check_boundaries → «R16f 단계 6-1 끝» / 6-2 = melos 네 줄 · 따로 도는 두 검사 · check_labels 직접 → «R16f 단계 6-2 끝»)
   단계 7 = «■ 제출» 명령 줄 뒤쪽(git status · name-status · 사전검사 ① · push · ① 출력 파일 · 정적 출력 파일 · ④ 줄 파일) → N7 · N5 ⓐ → «R16f 단계 7 끝»
   단계 8 = PowerShell 에서 $env:TEMP 한 줄(출력 = 저장 폴더 절대 경로 — 편집기 도구에는 이 절대 경로를 쓴다 · 편집기는 $env:TEMP 를 풀지 못한다) → 제출 글 ① 을 저장 파일에 새로 쓰기(«■ 제출» 저장 꼴) → «R16f 단계 8 끝»
   단계 9 = 제출 글 ② 를 저장 파일 끝에 덧붙이기(자체 점검 10줄 · «10항 줄 수» 상자(r16f_box2.txt) · 정적 출력 · ⓡ · ⓗ 둘째 줄 · 테스트 파일별 한 줄 = 출력 파일에서 AppendAllText 로 · check:labels 줄 = 편집기로 <L_APPS> 를 쓴 뒤 바꿔 넣기 한 줄) → «R16f 단계 9 끝»
   단계 10 = 제출 글 ③ · ④ · ⑤ + flutter test 한 줄(r16f_t_all.txt 끝 줄을 이 단계에서 화면에 띄워 그대로)을 덧붙이기 → N5 ⓑ → N1 · N9 · N10 · N6 · N8 · N3(사전검사 ②) → 채팅 두 줄(이 단계의 끝 채팅은 «단계 10 끝» 대신 그 두 줄 · 🔵 길면 묻지 않고 둘로 — 10-1 = ③ · ④ · ⑤ + flutter test 한 줄 덧붙이기 → «R16f 단계 10-1 끝» / 10-2 = N5 ⓑ 부터 채팅 두 줄까지)
■ 정적 라벨 — 🔴 **0개 더함 · 정확히 37**(lib/l10n/labels.dart 무수정 · T13 «lib/l10n/labels.dart:37»).
■ 테스트 최소 목록 (줄 14 · 테스트 23 · ✅ 조립 시제품 «+23») — 파일 하나 · 기존 도우미 재사용 = FakeShellFinishRepository · finishOverrides · stageTexts · shownTexts(test/shell_fakes.dart) · singleFixture(test/golden/golden_support.dart) · RecordingLinkOpener(domain_contracts/testing.dart) — 고치지 않는다
 R16f — test/onboarding_finish_kept_test.dart(줄 14 · 테스트 23 = KP-01 하나 · KP-02 셋 · KP-03 하나 · KP-04 넷 · KP-05 하나 · KP-06 셋 · KP-07 ~ 09 하나씩 · KP-10 셋 · KP-11 ~ 14 하나씩 · 391줄 = 덩어리 A 207줄 + 덩어리 B 184줄)
   🔴 견본 = 아래 두 덩어리 글자 그대로(파일 전문 · 차례 그대로 · 단언 하나도 빼거나 약하게 바꾸지 않는다) · 굵은 단언(빠지면 예고 변이가 산다 — N7 이 센다) = **같은 State(same(before))**(KP-01 · 07) · **단계 블록 글자 == stageTexts + 결과 글자**(KP-01) · **③④⑤ 칸 findsNothing**(KP-02) · **들어올 때 통과 = 칸 0**(KP-03) · **통과 아님 네 경우 = 칸 0 · 그 뒤 통과해도 0**(KP-04) · **다시 열림 = 한 칸 · 또 통과 = 결과 글자**(KP-05) · **통과가 풀림 = 칸 0 · 되살아나지 않음**(KP-06) · **새 목록·마무리 끝에도 결과 글자**(KP-07) · **떠났다 돌아오면 칸 0**(KP-08) · **빌더 null = 칸 0 · 오류 0**(KP-09) · **다른 차례의 서약 칸 = 그 단계에만**(KP-10) · **③ 이 같은 목록에서 열려도 ② 결과 글자 + ③ 칸**(KP-11) · **다른 슬롯이 서면 걷음**(KP-12) · **칸은 글 줄·기대치 아래**(KP-13) · **짧은 목록 뒤에도 오류 0**(KP-14):
      ┌── 덩어리 A 복사 시작(다음 줄부터 · 207줄 · 마지막 줄 = 빈 줄 · 단계 3 — 새 파일)
// test/onboarding_finish_kept_test.dart - R16f O-04 kept pledge slot (a passed
// pledge slot stays until the screen is left, other slots leave). ASCII only.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart' hide StepState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import 'golden/golden_support.dart';
import 'shell_fakes.dart';

const String kBefore = 'slot before';
const String kResult = 'slot result';

// A slot that holds its result text only in its own State, like the real slot.
class StateSlot extends StatefulWidget {
  const StateSlot(this.slotId, {super.key});

  final String slotId;

  @override
  State<StateSlot> createState() => _StateSlotState();
}

class _StateSlotState extends State<StateSlot> {
  String _text = kBefore;

  @override
  Widget build(BuildContext context) => TextButton(
    key: ValueKey<String>('state-slot-${widget.slotId}'),
    onPressed: () => setState(() => _text = kResult),
    child: Text(_text),
  );
}

// Every stage keeps its texts, only stage [index] gets the state and the slot.
OnboardingFinishVm stageAt(
  OnboardingFinishVm vm,
  int index,
  StepState state,
  String? slotId,
) => vm.copyWith(
  stages: <OnboardingFinishStage>[
    for (final (int k, OnboardingFinishStage s) in vm.stages.indexed)
      k == index
          ? s.copyWith(state: state, slotId: slotId, gate: null)
          : s.copyWith(slotId: null),
  ],
);

typedef Kept = ({
  StreamController<OnboardingFinishVm> vms,
  ProviderContainer container,
});

Kept keptOf({required ShellSlotBuilder? slots}) {
  final StreamController<OnboardingFinishVm> vms =
      StreamController<OnboardingFinishVm>.broadcast();
  addTearDown(() => unawaited(vms.close()));
  final ProviderContainer container = ProviderContainer(
    overrides: finishOverrides(
      repo: FakeShellFinishRepository(finish: (int call) => vms.stream),
      actions: null,
      slots: slots,
      opener: RecordingLinkOpener(),
    ),
  );
  addTearDown(container.dispose);
  return (vms: vms, container: container);
}

Future<void> pumpBody(WidgetTester tester, Kept k, Widget body) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: k.container,
      child: MaterialApp(home: Scaffold(body: body)),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> show(WidgetTester tester, Kept k, OnboardingFinishVm vm) async {
  k.vms.add(vm);
  await tester.pump();
  await tester.pump();
}

Future<void> tapSlot(WidgetTester tester, String slotId) async {
  await tester.tap(find.byKey(ValueKey<String>('state-slot-$slotId')));
  await tester.pump();
}

Finder slotAt(int index) => find.byKey(ValueKey<String>('o04-slot-$index'));

Finder slotIn(int index) => find.descendant(
  of: find.byKey(ValueKey<String>('o04-stage-$index')),
  matching: find.byType(StateSlot),
);

void main() {
  const String pledge = OnboardingSlotIds.pledgeWrite;
  const String bio = OnboardingSlotIds.biometricSign;
  final OnboardingFinishVm auto = singleFixture(
    FixturePaths.m8OnboardingFinishAuto,
    OnboardingFinishVm.fromJson,
  );
  final OnboardingFinishVm done = singleFixture(
    FixturePaths.m8OnboardingFinishDone,
    OnboardingFinishVm.fromJson,
  );
  final OnboardingFinishVm open = stageAt(
    auto,
    1,
    StepState.notStarted,
    pledge,
  );
  final OnboardingFinishVm passed = stageAt(auto, 1, StepState.verified, null);

  // -- KP-01: the passed pledge slot stays, same State, result text shown --
  testWidgets('KP-01 passed pledge slot stays', (WidgetTester tester) async {
    expect(auto.stages, hasLength(6)); // pre
    expect(auto.stages[1].slotId, pledge); // pre
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await tapSlot(tester, pledge);
    final State<StatefulWidget> before = tester.state(find.byType(StateSlot));
    await show(tester, k, passed);
    expect(tester.state(find.byType(StateSlot)), same(before));
    expect(find.text(kResult), findsOneWidget);
    expect(slotAt(1), findsOneWidget);
    expect(slotIn(1), findsOneWidget);
    expect(
      shownTexts(tester, find.byKey(const ValueKey<String>('o04-stage-1'))),
      <String?>[...stageTexts(passed.stages[1]), kResult],
    );
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-02: every other slot leaves when its stage passes --
  for (final c in <({String name, int index, String slotId})>[
    (name: 'biometric', index: 2, slotId: OnboardingSlotIds.biometricSign),
    (name: 'selftest', index: 3, slotId: OnboardingSlotIds.selftestRun),
    (name: 'recovery', index: 4, slotId: OnboardingSlotIds.recoveryChecksum),
  ]) {
    testWidgets('KP-02 other slot leaves ${c.name}', (
      WidgetTester tester,
    ) async {
      final Kept k = keptOf(slots: StateSlot.new);
      await pumpBody(tester, k, const OnboardingFinish());
      await show(
        tester,
        k,
        stageAt(auto, c.index, StepState.notStarted, c.slotId),
      );
      expect(slotIn(c.index), findsOneWidget); // pre
      await show(tester, k, stageAt(auto, c.index, StepState.verified, null));
      expect(slotAt(c.index), findsNothing);
      expect(find.byType(StateSlot), findsNothing);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- KP-03: already passed when the screen opens = no slot --
  testWidgets('KP-03 passed on entry no slot', (WidgetTester tester) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, passed);
    expect(find.byKey(const ValueKey<String>('o04-stage-1')), findsOneWidget);
    expect(find.byType(StateSlot), findsNothing);
    await show(tester, k, passed.copyWith(headline: '${passed.headline} '));
    expect(find.byType(StateSlot), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-04: the slot went away without a pass = not kept, not even later --
  for (final c in <({String name, StepState state})>[
    (name: 'notStarted', state: StepState.notStarted),
    (name: 'inProgress', state: StepState.inProgress),
    (name: 'failed', state: StepState.failed),
    (name: 'expired', state: StepState.expired),
  ]) {
    testWidgets('KP-04 slot gone without pass ${c.name}', (
      WidgetTester tester,
    ) async {
      final Kept k = keptOf(slots: StateSlot.new);
      await pumpBody(tester, k, const OnboardingFinish());
      await show(tester, k, open);
      expect(slotIn(1), findsOneWidget); // pre
      await show(tester, k, stageAt(auto, 1, c.state, null));
      expect(find.byType(StateSlot), findsNothing);
      await show(tester, k, passed);
      expect(find.byType(StateSlot), findsNothing);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

      └── 덩어리 A 복사 끝(이 줄 앞까지)
      ┌── 덩어리 B 복사 시작(다음 줄부터 · 184줄 · 단계 4 — 끝에 덧붙이기)
  // -- KP-05: opened again = the received slot once, passed again = kept --
  testWidgets('KP-05 opened again and passed again', (
    WidgetTester tester,
  ) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await show(tester, k, passed);
    expect(slotIn(1), findsOneWidget);
    await show(tester, k, open);
    expect(find.byType(StateSlot), findsOneWidget);
    expect(slotIn(1), findsOneWidget);
    await tapSlot(tester, pledge);
    await show(tester, k, passed);
    expect(find.byType(StateSlot), findsOneWidget);
    expect(find.text(kResult), findsOneWidget);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-06: the pass is undone = not drawn, a later pass does not bring it --
  for (final c in <({String name, StepState state})>[
    (name: 'notStarted', state: StepState.notStarted),
    (name: 'failed', state: StepState.failed),
    (name: 'expired', state: StepState.expired),
  ]) {
    testWidgets('KP-06 pass undone ${c.name}', (WidgetTester tester) async {
      final Kept k = keptOf(slots: StateSlot.new);
      await pumpBody(tester, k, const OnboardingFinish());
      await show(tester, k, open);
      await show(tester, k, passed);
      expect(slotIn(1), findsOneWidget); // pre
      await show(tester, k, stageAt(auto, 1, c.state, null));
      expect(find.byType(StateSlot), findsNothing);
      await show(tester, k, passed);
      expect(find.byType(StateSlot), findsNothing);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- KP-07: a fresh list and the finished list keep it until the screen is
  // left --
  testWidgets('KP-07 fresh list and finished list keep it', (
    WidgetTester tester,
  ) async {
    expect(done.stages[1].state, StepState.verified); // pre
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await tapSlot(tester, pledge);
    final State<StatefulWidget> before = tester.state(find.byType(StateSlot));
    await show(tester, k, passed);
    await show(tester, k, passed.copyWith(headline: '${passed.headline} '));
    expect(find.text(kResult), findsOneWidget);
    await show(tester, k, done);
    expect(find.byKey(const Key('o04-done')), findsOneWidget);
    expect(find.text(kResult), findsOneWidget);
    expect(tester.state(find.byType(StateSlot)), same(before));
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-08: left and opened again = no slot --
  testWidgets('KP-08 left and opened again no slot', (
    WidgetTester tester,
  ) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await show(tester, k, passed);
    expect(slotIn(1), findsOneWidget); // pre
    await pumpBody(tester, k, const SizedBox.shrink());
    await pumpBody(tester, k, const OnboardingFinish());
    expect(find.byKey(const ValueKey<String>('o04-stage-1')), findsOneWidget);
    expect(find.byType(StateSlot), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-09: no slot builder = no slot, no error --
  testWidgets('KP-09 builder null no slot', (WidgetTester tester) async {
    final Kept k = keptOf(slots: null);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await show(tester, k, passed);
    expect(find.byKey(const ValueKey<String>('o04-stage-1')), findsOneWidget);
    expect(slotAt(1), findsNothing);
    expect(tester.takeException(), isNull);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-10: the pledge slot at any other stage stays there only --
  for (final c in <({String name, int index})>[
    (name: 'first', index: 0),
    (name: 'fourth', index: 3),
    (name: 'last', index: 5),
  ]) {
    testWidgets('KP-10 pledge slot at another stage ${c.name}', (
      WidgetTester tester,
    ) async {
      final Kept k = keptOf(slots: StateSlot.new);
      await pumpBody(tester, k, const OnboardingFinish());
      await show(
        tester,
        k,
        stageAt(auto, c.index, StepState.inProgress, pledge),
      );
      await show(tester, k, stageAt(auto, c.index, StepState.verified, null));
      expect(slotIn(c.index), findsOneWidget);
      expect(find.byType(StateSlot), findsOneWidget);
      expect(find.text(ShellLabels.retry), findsNothing);
    });
  }

  // -- KP-11: the next stage opens in the same list, both slots are drawn --
  testWidgets('KP-11 next stage slot opens beside it', (
    WidgetTester tester,
  ) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await tapSlot(tester, pledge);
    await show(tester, k, stageAt(passed, 2, StepState.notStarted, bio));
    expect(
      find.descendant(of: slotAt(1), matching: find.text(kResult)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: slotAt(2), matching: find.text(kBefore)),
      findsOneWidget,
    );
    expect(find.byType(StateSlot), findsNWidgets(2));
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-12: another slot at that stage drops the kept one --
  testWidgets('KP-12 another slot at the stage drops it', (
    WidgetTester tester,
  ) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, open);
    await show(tester, k, passed);
    expect(slotIn(1), findsOneWidget); // pre
    await show(tester, k, stageAt(auto, 1, StepState.verified, bio));
    expect(
      find.byKey(const ValueKey<String>('state-slot-$bio')),
      findsOneWidget,
    );
    await show(tester, k, passed);
    expect(find.byType(StateSlot), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-13: the kept slot sits under the stage texts, not above them --
  testWidgets('KP-13 kept slot under the stage texts', (
    WidgetTester tester,
  ) async {
    expect(auto.stages[0].lines, isNotEmpty); // pre
    final OnboardingFinishVm first = stageAt(auto, 0, StepState.verified, null);
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(tester, k, stageAt(auto, 0, StepState.inProgress, pledge));
    await show(tester, k, first);
    expect(
      shownTexts(tester, find.byKey(const ValueKey<String>('o04-stage-0'))),
      <String?>[...stageTexts(first.stages[0]), kBefore],
    );
    expect(find.text(ShellLabels.retry), findsNothing);
  });

  // -- KP-14: a shorter list before the full list is no error --
  testWidgets('KP-14 shorter list then full list', (WidgetTester tester) async {
    final Kept k = keptOf(slots: StateSlot.new);
    await pumpBody(tester, k, const OnboardingFinish());
    await show(
      tester,
      k,
      auto.copyWith(stages: <OnboardingFinishStage>[auto.stages.first]),
    );
    await show(tester, k, passed);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey<String>('o04-stage-5')), findsOneWidget);
    expect(find.byType(StateSlot), findsNothing);
    expect(find.text(ShellLabels.retry), findsNothing);
  });
}
      └── 덩어리 B 복사 끝(이 줄 앞까지)
🔵 Bob 은 이 변이를 돌리지 않는다(통합 담당 · C4 가 돌린다) — 견본 글자를 그대로 쓰고 N7 을 통과하면 된다 · 🔴 예고 변이 42 — 괄호 = 잡는 테스트(✅ 조립 시제품 실측 · 숫자 = KP-NN 의 NN · «×n» = 그 테스트의 경우 n 개) · 🔵 «참고» 줄 = 기록만(보고 규칙 ③ 밖):
   🔴 = 잡는 테스트 하나뿐 — 최소 목록에서 굵게(✅ 조립 시제품 = **9**):
   [이름] 집합 비움(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 전부 남김(when 뺌)(02 ×3 · 12) · 생체(③)를 더함(02 · 12) · 🔴 셀프테스트(④)를 더함(02) · 🔴 복구 카드(⑤)를 더함(02) · 생체만(01 · 02 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) ·
   [적기] 통과 조건 뺌(04 ×4 · 06 ×3) · 시작 전도 통과로(04 · 06) · 🔴 진행 중도 통과로(04) · 실패도 통과로(04 · 06) · 만료도 통과로(04 · 06) · 앞 슬롯 안 봄(통과면 다 남김)(01 · 02 ×3 · 03 · 04 ×4 · 05 · 06 ×3 · 07 · 10 ×2 · 11 · 12 · 14) · 앞 VM 없으면 서약으로 침(01 · 02 ×3 · 03 · 04 ×4 · 05 · 06 ×3 · 07 · 10 ×2 · 11 · 12 · 14) · 앞이 아니라 뒤를 봄(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 옆 단계를 봄(i + 1)(01 · 04 ×4 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 열릴 때 미리 적음(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 한 번 본 슬롯은 나중 통과에도(04 ×4 · 06 ×3 · 12) · 🔴 앞 목록을 차례로 바로 읽음(stages[i])(14) · 차례 1 고정(10 ×3 · 13) ·
   [걷기] 통째 뺌(06 ×3 · 12) · 슬롯이 다시 설 때만(06 ×3) · 🔴 통과가 풀릴 때만(12) · 하나 걷을 때 모두(01 · 05 · 06 ×3 · 07 · 08 · 10 ×2 · 11 · 12 · 13) · 🔴 목록이 올 때마다 모두(07) · 🔴 마무리가 끝나면 모두(07) · 차례 1 고정(01 · 05 · 06 ×3 · 07 · 08 · 11 · 12) ·
   [수명] static — 떠나도 남음(08 · 10 ×2 · 11 · 12 · 14) ·
   [그리기] 남긴 것 안 그림(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 모든 단계에 1번 것(01 · 05 · 07 · 10 ×3 · 11 · 13) · 옆 단계 것(i + 1)(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 남긴 칸 키를 바꿈(01 · 05 · 07 · 11) · 같은 키 · 남긴 칸만 한 겹 감쌈(01 · 05 · 07 · 11) · 남긴 칸을 블록 끝에 따로(01 · 05 · 07 · 11) · 🔴 빌더 없는데 남긴 칸을 그림(09) · 남긴 칸 위에 셸 글자(01 · 13) · 남긴 칸 아래 셸 글자(01 · 13) · 🔴 칸을 글 줄 위로(13) ·
   [듣기] listen 뺌(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 앞뒤 바꿈(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 앞을 뒤로(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 뒤를 앞으로(01 · 05 · 06 ×3 · 07 · 08 · 10 ×3 · 11 · 12 · 13) · 값이 없으면 던짐(requireValue)(기존 O04 ×2).
   🔵 참고(**같은 결과 = 동등** · 테스트 몫 아님 · 기록만 · 조립 실측 = 5 다 살아남음): `kept ?? slotId` 로 차례 바꿈(슬롯이 있으면 그 차례의 남긴 것을 먼저 걷으므로 둘이 함께 있을 때가 없다) · 앞 VM null 가드 빼기(앞 VM 이 없으면 앞 슬롯도 없다) · 적는 값을 받은 이름 대신 상수로(남길 이름이 하나뿐) · listen 안 setState 더하기(같은 값을 watch 가 다시 그린다 — 정적 T10 이 잡는다) · 앞 VM 이 없을 때 남긴 것 비우기(그때는 남긴 것이 없다).
■ 정적 묶음 — 아래 30줄(조립 판 · 머리 «## T01» ~ «## T30» · T04 = lib 바뀐 파일 «정확히» 1(«29 1») · T05 = 지운 lib 줄 «정확히» 1 · T06 = 슬롯 사전 이름 줄 «정확히» 1 · T07 = _kept 줄 «정확히» 4 · T08 = _keepable 줄 «정확히» 2 · T09 = StepState.verified 줄 «정확히» 2 · T10 = 더한 lib 줄의 스크롤·글자·시계·탭·정렬 낱말 0 · T11 · T12 = 슬롯 이름 글자·다른 슬롯 이름 0 · 🔴 T13 · T14 · T15 = **정확히**(37 · 23 · 23) · T18 = 그 밖 패키지 파일 무변경 · T19 · T30 = 슬롯 자리 «정확히» 1 · T22 = 단계 차례 숫자 0 · T26 = 골든 파일 무변경 · 🔴 T27 = PNG **정확히** 100 · T29 = 전제 줄 «정확히» 9)을 파일로 꺼내 Git Bash 로 돌리고, 나온 출력 전부를 제출 글 ②(저장 파일)에 코드 블록 하나로 그대로 붙인다(대조에서 빼는 것 = 빈 줄·EXIT 표기·warning:·error: 줄·PowerShell 장식 줄·줄 머리 경과 시각뿐 · 🔴 출력은 줄이지 않는다 · 머리 ASCII · «EXIT:1» = 출력 없음 · 출력 줄 수(EXIT 줄 포함) = 125 · EXIT:1 = 12 · EXIT:0 = 18(✅ 조립 시제품) — 붙이기 전에 세어 같은지 본다 · 다르면 아래 «줄의 뜻과 기대» 와 T 머리마다 대조해 다른 T 를 찾는다 → 코드가 이 카드 글자와 다르면 코드를 고친다(새 커밋 · 제목 «정적 Txx» · 출력을 고치지 않는다) · 코드가 이 카드 글자 그대로인데도 다르면 멈추고 그 T 머리·출력 줄을 채팅으로(카드 구멍) · 꺼내기 = 줄 번호가 아니라 머리 «## T» 줄 30개 — 카드 줄이 밀려도 같은 30줄 · 해시가 지킨다)
  🔴 터미널에 붙여 넣어 돌리지 않는다(대화형 bash 는 ! 든 줄을 건너뛸 수 있다 · bash 라고만 치면 이 PC 에서는 WSL)
  실행 꼴(packages/ui_shell 에서 · PowerShell · 손으로 옮겨 쓰지 않는다):
  & "C:\Program Files\Git\bin\bash.exe" -c "mkdir -p ../../build && git show 'origin/main:docs/ai-context/send/R16f-Bob-O04P.md' | grep '^echo .## T[0-9][0-9] ' > ../../build/r16f_static.sh"
  git hash-object ../../build/r16f_static.sh   ← ffb053e2b33d8aac75929fb4f1d24db1e7cc703f(= 아래 30줄 · 다르면 멈추고 채팅으로)
  & "C:\Program Files\Git\bin\bash.exe" -c "LC_ALL=C.UTF-8 bash ../../build/r16f_static.sh > ../../build/r16f_static_out.txt"
  Select-String -Path ..\..\build\r16f_static_out.txt -Pattern '^EXIT:(?![01]$)'   ← 출력 없음이어야 한다(나오면 한 번 더 · 두 번째에도 나오면 멈추고 출력 파일 전부를 채팅으로)
  (Get-Content ..\..\build\r16f_static_out.txt).Count   ← 125(EXIT 줄 30 포함 · ✅ 조립 시제품)
  (Select-String -Path ..\..\build\r16f_static_out.txt -Pattern '^EXIT:1$').Count   ← 12
  (Select-String -Path ..\..\build\r16f_static_out.txt -Pattern '^EXIT:0$').Count   ← 18
  제출 글 ② 에 붙일 출력 = ..\..\build\r16f_static_out.txt 전부(build/ 는 .gitignore 대상 — git status 는 빈 채 · 커밋 0 · 할 일의 «미리 돌리기» 도 이 꼴 · 붙이는 법 = «■ 제출» 단계 9 — 파일에서 읽어 덧붙인다)
echo "## T01 new test file hangul literal 0"; git grep -nP "'[^'\n]*[\x{AC00}-\x{D7A3}]" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T02 test names ASCII"; git grep -nP "(testWidgets|test|group)\('[^']*[^\x00-\x7F]|^\s*'[^']*[^\x00-\x7F][^']*',?\s*$" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T03 testWidgets and test lines"; git grep -cE "^\s*(testWidgets|test)\(" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T04 lib changed files (exactly 1 - onboarding_finish 29 1)"; git diff --numstat origin/main...HEAD -- lib; echo "EXIT:$?"
echo "## T05 lib removed lines (exactly 1)"; git diff -U0 origin/main...HEAD -- lib | grep -E "^-[^-]"; echo "EXIT:$?"
echo "## T06 slot dictionary in lib (exactly 1)"; git grep -n "OnboardingSlotIds" -- lib; echo "EXIT:$?"
echo "## T07 kept map lines in lib (exactly 4)"; git grep -nw "_kept" -- lib; echo "EXIT:$?"
echo "## T08 keepable lines in lib (exactly 2)"; git grep -nw "_keepable" -- lib; echo "EXIT:$?"
echo "## T09 verified state in onboarding_finish (exactly 2)"; git grep -n "StepState\.verified" -- lib/src/onboarding/onboarding_finish.dart; echo "EXIT:$?"
echo "## T10 added lib lines scroll text time tap sort words 0"; git diff -U0 origin/main...HEAD -- lib | grep -nE "^\+[^+].*(setState|Scrollable|ensureVisible|showDialog|Timer|Future|unawaited|DateTime|ShellLabels|Text\(|Colors\.|Color\(|TextStyle|GlobalKey|KeepAlive|static final|late |ref\.read|InkWell|GestureDetector|onTap|onPressed|Tooltip|Semantics|AppRoutes|\.sort|reversed|\.first|\.last|length|\.join|FlagIds|runMode|operatingMode|SharedPreferences|\.headline|\.lines|\.title)"; echo "EXIT:$?"
echo "## T11 slot name strings in lib 0"; git grep -nE "PLEDGE_WRITE|BIOMETRIC_SIGN|SELFTEST_RUN|RECOVERY_CHECKSUM" -- lib; echo "EXIT:$?"
echo "## T12 other slot names in lib 0"; git grep -nE "OnboardingSlotIds\.(secret|biometric|selftest|recovery|viewer|supabase|values)" -- lib; echo "EXIT:$?"
echo "## T13 shell labels (exactly 37)"; git grep -cE "^\s*static const String " -- lib/l10n/labels.dart; echo "EXIT:$?"
echo "## T14 barrel exports (exactly 23)"; git grep -n "^export " -- lib/ui_shell.dart; echo "EXIT:$?"
echo "## T15 shell providers (exactly 23)"; git grep -nE "^final [A-Za-z]+<[^ ]+> shell" -- lib/src/shell_providers.dart; echo "EXIT:$?"
echo "## T16 imports outside the three packages 0"; git grep -nP "^import 'package:(?!domain_contracts/|flutter/|flutter_riverpod/|ui_shell/)" -- lib; echo "EXIT:$?"
echo "## T17 hangul literals in lib except labels 0"; git grep -nP "'[^'\n]*[\x{AC00}-\x{D7A3}]" -- lib ":!lib/l10n/labels.dart"; echo "EXIT:$?"
echo "## T18 frozen files in package (numstat 0 lines)"; git diff --numstat origin/main...HEAD -- . ":!lib/src/onboarding/onboarding_finish.dart" ":!test/onboarding_finish_kept_test.dart"; echo "EXIT:$?"
echo "## T19 slot key in one place (exactly 1)"; git grep -n "o04-slot-" -- lib; echo "EXIT:$?"
echo "## T20 R lines (retry findsNothing)"; git grep -c "retry), findsNothing" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T21 H lines (hasLength)"; git grep -c "hasLength(" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T22 added lib lines fixed index 0"; git diff -U0 origin/main...HEAD -- lib | grep -nE "^\+[^+].*(\[[0-9]|remove\([0-9]|== [0-9])"; echo "EXIT:$?"
echo "## T23 new test file non-ASCII 0 (comments included)"; git grep -nP "[^\x00-\x7F]" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T24 implements in new test 0"; git grep -n " implements " -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T25 if in new test 0"; git grep -n "if (" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T26 golden files changed (numstat 0 lines)"; git diff --numstat origin/main...HEAD -- test/golden; echo "EXIT:$?"
echo "## T27 golden PNG total (exactly 100)"; git ls-files -- "test/golden/goldens/*.png" | wc -l; echo "EXIT:$?"
echo "## T28 bare takeException 0"; git grep -nE "^\s*tester\.takeException\(\);" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T29 precondition marks (pre)"; git grep -c "// pre$" -- test/onboarding_finish_kept_test.dart; echo "EXIT:$?"
echo "## T30 slot widget drawn in one place (exactly 1)"; git grep -n "place(slot)" -- lib/src/onboarding/onboarding_finish.dart; echo "EXIT:$?"
  (줄의 뜻과 기대(✅ 조립 시제품 — 아래 수 전부 · 출력 125줄) — T01 · T02 = 0 · T03 = 한 줄(«test/onboarding_finish_kept_test.dart:14») ·
   🔴 T04 = 한 줄(«29 1 packages/ui_shell/lib/src/onboarding/onboarding_finish.dart» — 다른 lib 파일 줄 0 · 수가 다르면 «■ 화면» 글자와 다르다) · 🔴 T05 = 한 줄(«-    final String? slot = stage.slotId;») ·
   🔴 T06 = 한 줄(«  static const Set<String> _keepable = <String>{OnboardingSlotIds.pledgeWrite};») · 🔴 T07 = 4줄(이 차례 — «final Map<int, String> _kept = <int, String>{};» · «_kept.remove(i);» · «_kept[i] = s;» · «kept: _kept[i],») · 🔴 T08 = 2줄(선언 · when) ·
   🔴 T09 = 2줄(«if (a.slotId != null || a.state != StepState.verified) {» · 원래 있던 «StepState.verified => (Icons.check_circle_outline, cs.primary),») · T10 · T11 · T12 = 0(출력 없음 · EXIT:1) · 🔵 줄 번호는 달라도 된다 — 글자가 같으면 통과 ·
   🔴 T13 «lib/l10n/labels.dart:37»(**정확히**) · 🔴 T14 = **정확히** 23줄(무수정) · 🔴 T15 = **정확히** 23줄(무수정) · T16 · T17 = 0 · T18 = 0줄 + EXIT:0(그 밖 패키지 파일 무변경 — 기존 테스트·fakes·PNG·배럴·라벨·주입·pubspec·README 포함) ·
   🔴 T19 = 한 줄(«key: ValueKey<String>('o04-slot-$index'),») · T20 = 한 줄(«test/onboarding_finish_kept_test.dart:14») · T21 = 한 줄(«test/onboarding_finish_kept_test.dart:1») · T22 = 0(EXIT:1 — 단계 차례 숫자 0) · T23 · T24 · T25 = 0 ·
   🔴 T26 = 0줄 + EXIT:0(골든 파일 무변경) · 🔴 T27 «100»(**정확히**) · T28 = 0 · T29 = 한 줄(«test/onboarding_finish_kept_test.dart:9» — 최소 목록 «(전제)» 수) · 🔴 T30 = 한 줄(«child: place(slot),»))
  (🔵 git grep -c 가 0 인 파일은 줄로 나오지 않는다 — 출력 그대로 붙이고 «:0» 을 손으로 더하지 않는다 · git diff --numstat 는 바뀐 파일이 없으면 출력 0줄 · EXIT:0 · T05 · T10 · T22 의 EXIT = grep 의 종료 코드(한 줄 나오면 0))
■ 골든 — **새 PNG 0**(--update-goldens 0 · 골든 테스트 파일 0 · PNG 를 열지 않는다) · 기존 o04_auto · o04_advisory 4장과 나머지 96장 = 바이트 그대로(flutter test 가 그대로 통과하는지로 본다 · T26 0줄 · T27 100).
■ 질문 파일 (형식 = docs/ai-context/inbox/README.md · 🔴 새 파일을 만들지 않는다 — 조립 커밋이 만든 빈 표가 이미 있다)
· O04P_questions.md — 🔴 물을 것이 **있을 때만** 표 끝에 새 행을 더한다(머리말의 «다음 번호» Q1·A1 에서 이어 · 다른 질문 파일 수정 0 · 새 행 상태 «⬜ 미답» · 답 칸 비움 · 칸 안 세로 막대 금지 · 카드ID 칸 = «R16f-Bob-O04P» · 행 앞 접두 = «O-04:» · 파일 끝 = 표 마지막 행 뒤 줄바꿈 하나(빈 줄 0)) · 물을 것이 없으면 이 파일을 건드리지 않는다(기대 = 새 행 0 · 커밋 둘).
· 적을 것(있으면): 더 필요해 보인 정적 라벨(🔴 만들지 말고 행으로) · 문서에 없어 정한 것 전부.
· 적지 않을 것(카드가 정함): 남길 칸이 서약 하나인 것 · ③④⑤ 를 빼는 것 · 적는 때·걷는 때 · 자리·키 무변경 · 새 글자 0 · 스크롤 0 · 테스트 새 파일 · 가짜 칸 꼴 · 골든 0 · 읽기 오류 뒤 결과 문장이 없는 것 · ListView 가 먼 칸을 버리는 것 · 계약 주석 예외(미결 332).
· 🔴 행을 쓰기 전에 그 내용을 카드에서 찾는다 · «카드대로» 행 금지 · 행을 썼으면 질문 파일은 브랜치에 커밋한다((3)) · 기대 = 새 행 0 → ④ · ⑤ = «없음» 기대.
■ 제출 (= 쓰기 단계 6~10)
  (단계 6 — 할 일 커밋(단계 5 까지)이 끝난 뒤 · flutter test 두 줄은 출력 파일로 받는다(단계 9 · 10 이 그 파일에서 읽는다 — 다른 답에서 기억으로 옮기지 않는다 · 고쳐서 다시 돌리면 두 파일도 다시 받는다))
  cd packages/ui_shell
  flutter test test/onboarding_finish_kept_test.dart | Out-File -Encoding utf8 $env:TEMP\r16f_t_kp.txt; Get-Content -Encoding UTF8 $env:TEMP\r16f_t_kp.txt | Select-Object -Last 1   ← 끝 줄 그대로 — 줄 머리 시각까지(«+23: All tests passed!» · 시각은 실행마다 다름 · C4r14a-2)
  flutter test | Out-File -Encoding utf8 $env:TEMP\r16f_t_all.txt; Get-Content -Encoding UTF8 $env:TEMP\r16f_t_all.txt | Select-Object -Last 1   ← 옵션 없이 전부 통과 — 끝 줄 그대로 — 줄 머리 시각까지(기대 = 시작 기준 N + 23 — 511 → «+534: All tests passed!» · N 이 다르면 N + 23 · 실패가 있으면 그 파일 끝 20줄을 보고 고친다)
  cd ../..
  & "C:\Program Files\Git\bin\bash.exe" tool/check_boundaries.sh   ← Git Bash 전체 경로(C4r5a-2) · 실패 0 · 🔵 main 에 원래 있는 🟡 2건(ui_journal · ui_safety 의 [C-5] 한국어 문자열 — ✅ 드라이런 실측)은 이 카드와 무관 — 그대로 둔다 · 끝 줄 «✅ 실패 항목 없음» 이면 통과
  melos.bat run format              ← 🔴 아래 네 줄은 한 줄씩 차례로 친다(PowerShell 5.1 은 && 를 모른다 · 앞 줄이 SUCCESS 일 때만 다음 줄)
  melos.bat run analyze
  melos.bat run test
  melos.bat run test:contracts      ← format · analyze · test = SUCCESS · test:contracts = 🔵 아래 check:labels 줄 · domain_contracts 끝 줄 «+756 ~30: All tests passed!»(✅ 2026-12-02 조립 시제품 · 수가 달라도 끝이 «All tests passed!» 면 통과 · 나온 수 그대로 적는다) · 🔴 melos.bat run test 가 5분 넘게 출력이 없으면 Ctrl+C 로 끊고
     packages/ui_shell 에서 flutter test(위 줄) + melos.bat run test:contracts 만 · test:contracts 도 5분 넘게 출력이 없으면 Ctrl+C 로 끊고 melos.bat run check:boundaries · packages/domain_contracts 에서 dart test(끝 줄 «All tests passed!») 를 하나씩(C4r16b-5) —
     끊은 사실을 ② 끝에 한 줄로 · «Some tests failed»·«FAILED» 0건 · format 0 changed(🔴 백그라운드·파이프 금지)
  🔵 check:labels(test:contracts 의 둘째 단계)는 main 에서 이미 🔴 — [FAIL] C-5 ① 한글 문자열 리터럴 = apps/app_operator_android/lib/**(엔진·조립 레인 몫 · 이 카드 무관 · 줄 수는 늘 바뀌므로 카드에 적지 않았다) — test:contracts 가 그 단계에서 FAILED 로 끝나면 멈추지 않는다(🔵 main 이 고쳐져 SUCCESS 로 끝나도 멈추지 않는다 — 아래 «check_labels 직접» 종료 0 · [FAIL] 0 꼴):
     ⓐ 그 출력의 [FAIL] 줄에 packages/ui_shell 경로가 0 인지 눈으로(있으면 이 카드 결함 — 고친다 · 새 커밋) ⓑ melos.bat run check:boundaries 와 packages/domain_contracts 에서 dart test(끝 줄 «All tests passed!») 를 따로 — 둘 다 통과 ⓒ apps 줄 수 = 아래 «check_labels 직접» 다섯 줄이 센다(C4r9a-2 — test:contracts 화면 출력에서 세지 않는다 · melos 를 끊었어도 이 다섯 줄은 돈다)
  따로 도는 두 검사(🔴 아래 check:labels 줄이 «통과» 라고 적는 근거 — 건너뛰면 거짓 주장 · test:contracts 가 check:labels 에서 멈추면 그 뒤가 돌지 않으므로 늘 따로 돌린다):
  melos.bat run check:boundaries   ← 실패 0(위 tool/check_boundaries.sh 와 같은 검사를 melos 로 부른다)
  cd packages/domain_contracts
  dart test   ← 끝 줄 «+756 ~30: All tests passed!»(수가 달라도 «All tests passed!» 면 통과)
  cd ../..
  check_labels 직접(저장소 뿌리 · Git Bash 경로로 · melos 를 거치지 않는다 · C4r9a-2):
     & "C:\Program Files\Git\bin\bash.exe" -c "mkdir -p build && LC_ALL=C.UTF-8 bash packages/domain_contracts/tool/check_labels.sh > build/r16f_labels.txt 2>&1"
     $LASTEXITCODE   ← 1(main 원래 🔴) · 🔵 0 이고 아래 [FAIL] 수도 0 이면 main 이 고쳐진 것 — 멈추지 않는다(② 끝 줄 = 아래 «통과» 상자) · 2 나 그 밖 값만 멈추고 build\r16f_labels.txt 전부를 채팅으로(경보 피로 방지)
     (Get-Content -Encoding UTF8 build\r16f_labels.txt | Select-String -Pattern '^\[FAIL\]' | Measure-Object).Count   ← 1(C-5 ① 한 종 · 위 종료 코드가 0 이면 0 이 정상 · 그 밖 수면 멈추고 그 파일 전부를 채팅으로)
     (Get-Content -Encoding UTF8 build\r16f_labels.txt | Select-String -SimpleMatch '/apps/' | Measure-Object).Count   ← <N>(잰 수 — 카드 숫자 없음 · 이 수를 손으로 옮기지 않는다 — 단계 9 의 바꿔 넣기 한 줄이 같은 명령으로 다시 센다)
     (Get-Content -Encoding UTF8 build\r16f_labels.txt | Select-String -SimpleMatch '/packages/ui_shell/' | Measure-Object).Count   ← 0(1 이상이면 이 카드 결함 — 고친다 · 새 커밋)
  git status --short   ← 🔴 비어 있어야 다음으로(build/ 는 .gitignore 대상)
  git diff --name-status origin/main...HEAD
     ← 기대(이 두 줄만 · 질문 행을 쓴 때는 M docs/ai-context/inbox/O04P_questions.md 까지 세 줄): M packages/ui_shell/lib/src/onboarding/onboarding_finish.dart · A packages/ui_shell/test/onboarding_finish_kept_test.dart ·
        그 밖의 줄(특히 M lib/ui_shell.dart · M lib/l10n/labels.dart · M lib/src/shell_providers.dart · M test/shell_fakes.dart · M test/onboarding_finish_test.dart · M 기존 테스트 · M PNG · M pubspec.yaml · M README.md · M test/golden/** · apps/** · packages/domain_contracts/** · 다른 ui_* · 다른 질문 파일) = 금지 — 멈추고 채팅으로
  사전검사 ① 코드만(저장소 뿌리 · 마지막 커밋 바로 뒤 · 출력은 채팅에 붙이지 않는다 · 12 §3 공통 조문 — 이 카드 가짜에 공장 0 · if 0 → --factory-if 0):
     [Console]::OutputEncoding = [Text.Encoding]::UTF8      ← PowerShell 5.1 이면 먼저 한 번(C4r5e-5)
     dart tool/precheck.dart --base origin/main --collection-if 0 --factory-if 0
     ← 🔴 가 하나라도 있으면 푸시하지 않는다 — 고친다(테스트만 · if 를 다른 꼴로 감추지 않는다) → 고칠 때마다 새 커밋((3)·(4)… · 제목 = 그 커밋 몫 + 실제 출처 낱말 — 예: «[M8] R16f (3) 사전검사 T1 else 없는 if» · 고정 제목 금지 · amend 금지 · melos.bat run format:fix 먼저) → 다시 돌려 🔴 0 · 🟡 는 멈춤 아님(✅ 조립 시제품 🔴 0 · 🟡 0).
  git push -u origin ui/m8-o04-kept-slot
  ① 에 붙일 출력 — 파일로 받는다(C4r14b-5 · 화면 복사·문자열 안 "$x" 배열 0):
     [Console]::OutputEncoding = [Text.Encoding]::UTF8
     git -c core.quotePath=false diff --name-status origin/main...HEAD | Out-File -Encoding utf8 $env:TEMP\r16f_ns.txt
     git log --oneline origin/main..HEAD | Out-File -Encoding utf8 $env:TEMP\r16f_log.txt
     (Get-Content -Encoding UTF8 $env:TEMP\r16f_ns.txt).Count   ← 2(바뀐 파일 — 위 기대 목록을 세어도 2 · 질문 행을 썼으면 3)
     (Get-Content -Encoding UTF8 $env:TEMP\r16f_log.txt).Count   ← 2(커밋 — (3)… 을 만들었으면 그만큼 더)
  cd packages/ui_shell → 위 «정적 묶음» 의 실행 꼴(파일로 꺼내 Git Bash · EXIT 확인 · 출력 = ..\..\build\r16f_static_out.txt) → cd ../..   ← ② 에 붙일 출력
  ④ 에 붙일 줄 — [Console]::OutputEncoding = [Text.Encoding]::UTF8 뒤 git -c core.quotePath=false diff origin/main...HEAD -- docs/ai-context/inbox/O04P_questions.md | Out-File -Encoding utf8 $env:TEMP\r16f_q.txt
  N7 · N5 ⓐ 자기 대조(아래) → 다르면 고친다(새 커밋 · push 한 번 더 · ① 출력·정적 출력·사전검사 ① · ④ 줄 파일 · flutter test 두 출력 파일을 다시 받는다) → 채팅 «R16f 단계 7 끝»
  PR 은 만들지 않습니다 · 라벨도 붙이지 않습니다. PR 제목: [M8] O-04 서약 칸 결과 문장(R16f)
  🔴 제출 글 = 아래 ①~⑤ 의 **전문**(재료·요약·«출력은 위와 같음» 이 아님) + 끝 flutter test 한 줄 — 채팅에 내지 않고 저장 파일 $env:TEMP\R16f-Bob-O04P_submit.md 로(C4r5a-1) · **세 번 나눠 쓴다**(C4r7a-8 — 단계 8 = ① 새로 쓰기 · 단계 9 = ② 덧붙이기 · 단계 10 = ③ · ④ · ⑤ + flutter test 한 줄 덧붙이기) ·
     저장 = UTF-8 **BOM 없이** · 줄 끝 LF(C4r14b-5 · C4Q-3) — 한국어 글(머리 · 복사 상자 · 괄호 · 서술 · 골든 표)은 편집기 도구로 쓰고(«UTF-8(BOM 없음) · LF» · 새로 쓰기 / 끝에 넣기 · 🔴 편집기 도구에는 절대 경로 — 단계 8 의 $env:TEMP 출력 + \R16f-Bob-O04P_submit.md) · 🔴 PowerShell 명령 줄에 한국어 글을 쳐 넣지 않는다(코드 페이지 깨짐 — C4O-2 · 🔵 범위 = 제출 글 저장·덧붙이기 · 검색 명령 — 커밋 제목은 «■ 할 일» 글자 그대로(한국어 포함) git commit 한다) ·
     출력 파일(① r16f_ns.txt · r16f_log.txt · ② build\r16f_static_out.txt · ④ 질문 행이 있을 때만 r16f_q.txt 의 «+|» 줄)은 손으로 다시 치지 않고 이 꼴 한 줄로 파일 끝에 코드 블록째 덧붙인다(답 길이 절약 · 글자 그대로 · 저장소 뿌리에서):
       [IO.File]::AppendAllText("$env:TEMP\R16f-Bob-O04P_submit.md", '```' + "`n" + ((Get-Content -Encoding UTF8 <출력 파일>) -join "`n") + "`n" + '```' + "`n", (New-Object Text.UTF8Encoding($false)))
       (④ 만 <출력 파일> 자리에 (Get-Content -Encoding UTF8 $env:TEMP\r16f_q.txt | Select-String -Pattern '^\+\|' | ForEach-Object { $_.Line }) · 덧붙이기 전 파일 끝이 줄바꿈 하나인지 본다 · Set-Content · Out-File · > · 화면 복사로 저장 파일을 쓰지 않는다 ·
        🔴 이 한 줄은 블록마다 **한 번만** 돈다 — 같은 출력 파일로 두 번 돌리거나 «정적 묶음 출력:» 머리 줄을 편집기로 쓸 때 빈 울타리를 함께 넣지 않는다(아래 N10)) ·
     코드 블록 울타리 = 백틱 세 개(```)뿐(🔴 네 개 이상 0 — C4Q-2) ·
     🔴 채팅 답 = 두 줄뿐(단계 10 끝): «R16f-Bob-O04P 제출 글 저장했음: <(Resolve-Path $env:TEMP\R16f-Bob-O04P_submit.md).Path 출력>» · 사전검사 ② 끝 줄 한 줄 · 대화 요약(Previous conversation summary)을 내지 않는다.
  PR 본문 5섹션을 저장 파일로 — 🔴 아래 섹션 머리 다섯 줄을 글자 그대로(사전검사 R1 · ② 머리의 «12항» 은 그대로 — 아래 자체 점검 상자는 10줄이지만 머리 글자는 사전검사가 정한다 · 🔴 «10항» 으로 고치면 🔴 R1):
      ┌── 섹션 머리 복사 시작(다음 줄부터 · 5줄)
## ① 구현한 화면 ID · 바뀐 파일 · 커밋
## ② 자체 점검 12항 · 정적 묶음 · 명령 출력
## ③ 스크린샷 서술 · 골든 표
## ④ 질문 목록
## ⑤ 추측한 것 목록
      └── 섹션 머리 복사 끝(이 줄 앞까지)
      🔴 N1 — 저장 파일 첫 줄 = «## ① 구현한 화면 ID · 바뀐 파일 · 커밋» — 그 위에 아무 글도 두지 않는다(머리말·구분선 금지). (🔵 N 번호 = 이월 이름 그대로 — N2 · N4 없음(골든 dy 0) · 하는 차례 = 단계 7 에서 N7 → N5 ⓐ · 단계 10 에서 N5 ⓑ → N1 → N9 → N10 → N6 → N8 → N3)
      🔴 N5 — 정적 T20 · T21 · T29 줄 대조(C4r16b-1) — ⓐ 단계 7 = 붙일 정적 출력의 T20 · T21 · T29 줄을 위 «줄의 뜻과 기대» 의 수와 대조한다(이 카드 = T20 «test/onboarding_finish_kept_test.dart:14» · T21 «test/onboarding_finish_kept_test.dart:1» · T29 «test/onboarding_finish_kept_test.dart:9») — 다르면 내지 말고 테스트를 고친다(출력을 고치지 않는다 · 새 커밋 · 다시 돌려 같은지 본다 · git push 한 번 더 · 다시 받는다) ·
        ⓑ 단계 10(C4r9a-1) = 저장 파일의 «ⓡ = T20 출력:» · «ⓗ = T21 출력:» **바로 다음 줄**이 정적 출력의 그 줄과 글자 그대로 같은지(각각 1) — 저장소 뿌리에서(🔵 이 카드는 T03 과 T20 줄이 같은 글자라 «줄 수 세기»로는 못 본다 — 머리 줄과 짝으로 본다):
        $t20 = (Get-Content -Encoding UTF8 build\r16f_static_out.txt | Select-String -SimpleMatch '## T20 ' -Context 0,1).Context.PostContext[0]
        [regex]::Matches([IO.File]::ReadAllText("$env:TEMP\R16f-Bob-O04P_submit.md", [Text.Encoding]::UTF8), '(?m)^\S+ = T20 [^\n]*\n' + [regex]::Escape($t20) + '$').Count   ← 1(0 이면 ⓡ 둘째 줄이 빠졌거나 손으로 썼다 — 그 줄을 지우고 단계 9 의 ⓡ 덧붙이기 한 줄로 다시)
        $t21 = (Get-Content -Encoding UTF8 build\r16f_static_out.txt | Select-String -SimpleMatch '## T21 ' -Context 0,1).Context.PostContext[0]
        [regex]::Matches([IO.File]::ReadAllText("$env:TEMP\R16f-Bob-O04P_submit.md", [Text.Encoding]::UTF8), '(?m)^\S+ = T21 [^\n]*\n' + [regex]::Escape($t21) + '$').Count   ← 1(0 이면 ⓗ 둘째 줄 — 같은 꼴로 다시)
      🔴 N7 — 굵은 단언별 등장 수 대조(C4r6a-1 · C4r6b-1 · C4r6c2-2 · 굵은 단언마다 그 단언의 고유 글자로) — 저장소 뿌리에서 아래 줄들을 돌려 기대 수와 대조한다 ·
        C4r9b-2 — **기대 수 = 최소**: 나온 수가 **적으면** 내지 말고 그 경우의 단언을 더한다(새 커밋) · **많으면** 더한 단언이다 — 그대로 둔다 · 🔴 예외 = 끝 줄 «if (» 하나만 «정확히 0»(출력 없음) · 통합 담당 · C4 도 «기대 이상» 으로 대조한다 · 출력은 붙이지 않는다 · 기대 수 = ✅ 조립 시제품 실측:
     git grep -c -F "expect(tester.state(find.byType(StateSlot)), same(before));" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 2(KP-01 · 07 · 같은 State — «키를 바꿈» · «한 겹 감쌈» · «따로 그림»)
     git grep -c -F "<String?>[...stageTexts(passed.stages[1]), kResult]," -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-01 · 단계 블록 글자 전부 — «셸 글자 더함»)
     git grep -c -F "<String?>[...stageTexts(first.stages[0]), kBefore]," -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-13 · 칸은 글 줄 아래 — «칸을 글 줄 위로»)
     git grep -c -F "expect(find.text(kResult), findsOneWidget);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 4(KP-01 · 05 · 07 · 결과 글자)
     git grep -c -F "expect(slotAt(1), findsOneWidget);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-01 · 자리 키 그대로)
     git grep -c -F "expect(slotAt(c.index), findsNothing);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-02 · ③④⑤ 는 빠진다)
     git grep -c -F "expect(find.byType(StateSlot), findsNothing);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 10(KP-02 · 03 · 04 · 06 · 08 · 12 · 14)
     git grep -c -F "expect(slotIn(c.index), findsOneWidget);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 2(KP-02 전제 · KP-10)
     git grep -c -F "expect(find.byType(StateSlot), findsOneWidget);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 3(KP-05 · 10 · 한 칸만)
     git grep -c -F "await pumpBody(tester, k, const SizedBox.shrink());" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-08 · 떠남 — «static»)
     git grep -c -F "expect(slotAt(1), findsNothing);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-09 · 빌더 null)
     git grep -c -F "expect(tester.takeException(), isNull);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 2(KP-09 · 14 · 오류 0)
     git grep -c -F "expect(find.byKey(const Key('o04-done')), findsOneWidget);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-07 · 마무리 끝)
     git grep -c -F "find.descendant(of: slotAt(1), matching: find.text(kResult))," -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-11)
     git grep -c -F "expect(find.byType(StateSlot), findsNWidgets(2));" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-11 · 두 칸)
     git grep -c -F "find.byKey(const ValueKey<String>('state-slot-" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-12 양성 기준점)
     git grep -c -F "expect(find.byKey(const ValueKey<String>('o04-stage-1')), findsOneWidget);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 3(KP-03 · 08 · 09 양성 기준점)
     git grep -c -F "expect(find.byKey(const ValueKey<String>('o04-stage-5')), findsOneWidget);" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 1(KP-14 양성 기준점)
     git grep -c -F "// pre" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 9(전제 · 정적 T29 와 같은 수)
     git grep -c -F "if (" -- packages/ui_shell/test/onboarding_finish_kept_test.dart   ← 출력 없음(🔴 «정확히 0» · C4r8a-1 — 한 줄이라도 나오면 내지 말고 그 자리를 견본 글자로 고친다 · 새 커밋)
      🔴 N9 — ② 끝 check:labels 줄 1(C4r6c2-5) · 자리표시 0 · 잰 수 1(C4r9a-2) · «N» 글자 0(C4r8a-5) — 저장 뒤 저장소 뿌리에서:
        (Get-Content -Encoding UTF8 $env:TEMP\R16f-Bob-O04P_submit.md | Select-String -SimpleMatch 'check:labels = ' | Measure-Object).Count   ← 1(0 이면 내지 말고 ② 끝에 아래 «check:labels 줄» 상자를 더한 뒤 바꿔 넣기 한 줄을 돌린다)
        (Get-Content -Encoding UTF8 $env:TEMP\R16f-Bob-O04P_submit.md | Select-String -SimpleMatch '<L_APPS>' | Measure-Object).Count   ← 0(1 이면 단계 9 의 바꿔 넣기 한 줄을 돌린다)
        $n = (Get-Content -Encoding UTF8 build\r16f_labels.txt | Select-String -SimpleMatch '/apps/' | Measure-Object).Count
        (Get-Content -Encoding UTF8 $env:TEMP\R16f-Bob-O04P_submit.md | Select-String -SimpleMatch "apps/** $n" | Measure-Object).Count   ← 1(0 이면 ② 끝 줄의 수가 잰 수와 다르다 — 그 수를 지우고 <L_APPS> 로 되돌린 뒤 바꿔 넣기 한 줄을 다시 돌린다 · 손으로 고치지 않는다)
        (Get-Content -Encoding UTF8 $env:TEMP\R16f-Bob-O04P_submit.md | Select-String -CaseSensitive -Pattern 'apps/\*\* N' | Measure-Object).Count   ← 0(검색어 = ASCII — 명령 줄에 한국어 0)
      🔴 N10 — 빈 코드 블록 0 · 울타리 짝(C4r8a-6) — 저장 뒤:
        ([regex]::Matches([IO.File]::ReadAllText("$env:TEMP\R16f-Bob-O04P_submit.md"), '(?m)^```\n\n?```$')).Count   ← 0(울타리 줄 바로 다음 줄이 울타리이거나 빈 줄 하나 뒤 울타리 = 빈 블록 · 1 이상이면 그 빈 블록을 지운다)
        (Get-Content -Encoding UTF8 $env:TEMP\R16f-Bob-O04P_submit.md | Select-String -Pattern '^```$' | Measure-Object).Count   ← 8(블록 4 × 2 — ① 둘(바뀐 파일 · 커밋 목록) · ② 둘(10항 줄 수 · 정적 묶음 출력) · 🔵 질문 행을 써서 ④ 에 블록이 있으면 10 · 홀수면 울타리가 깨졌다 — 다시 저장)
      🔴 N6 — 깨진 글자 0 자기 확인(C4O-2) — 저장 뒤 저장소 뿌리에서:
     (Get-Content -Encoding UTF8 $env:TEMP\R16f-Bob-O04P_submit.md | Select-String -SimpleMatch '| R16f-Bob-O04P | ' | Measure-Object).Count   ← 0(질문 행을 썼으면 그 행 수 = ④ 의 «+|» 줄 수 · 검색어 = ASCII)
     (Get-Content -Encoding UTF8 $env:TEMP\R16f-Bob-O04P_submit.md | Select-String -Pattern '[\uFFFD\u4E00-\u9FFF]' | Measure-Object).Count   ← 0(제출 글에는 한자도 U+FFFD 도 한 글자도 없다 · 1 이상이면 저장·붙이기 꼴이 틀림 — 내지 말고 다시 저장)
      🔴 N8 — CR 0 · 울타리 백틱 세 개 자기 확인(C4Q-2 · C4Q-3):
     ([IO.File]::ReadAllText("$env:TEMP\R16f-Bob-O04P_submit.md").Split([char]13).Count - 1)   ← 0(🔴 CR 0 · 1 이상이면 저장 꼴이 틀림 — 내지 말고 다시 저장)
     (Get-Content -Encoding UTF8 $env:TEMP\R16f-Bob-O04P_submit.md | Select-String -Pattern '^````' | Measure-Object).Count   ← 0(🔴 백틱 네 개 이상으로 여는 울타리 0)
      🔴 N3 — 내기 전 사전검사 ② 한 번 — 제출 글 전체(①~⑤ + flutter test 한 줄)를 저장소 밖 파일($env:TEMP\R16f-Bob-O04P_submit.md · BOM 없이 · 커밋 0)에 저장한 뒤 저장소 뿌리에서:
     [Console]::OutputEncoding = [Text.Encoding]::UTF8
     dart tool/precheck.dart --base origin/main --collection-if 0 --factory-if 0 --report $env:TEMP\R16f-Bob-O04P_submit.md | Out-File -Encoding utf8 $env:TEMP\r16f_pre2.txt; Get-Content -Encoding UTF8 $env:TEMP\r16f_pre2.txt | Select-Object -Last 1
        ← 🔴 출력 끝 줄 «── 결과: 🔴 0 · …» 를 눈으로 확인한 뒤에만 낸다(🔴 1 이상이면 글을 고쳐 다시 돌린다 · R6(ⓡ ↔ T20 · ⓗ ↔ T21) · R7(check:labels 수 재실측) · R8(② 상자 뒤 빈 줄) · R9(① 블록 줄 수 · 깨진 글자)가 저절로 돈다 — 🟡 R7 · R8 이 나오면 그 줄을 고친 뒤 다시 돌린다) · 출력은 채팅에 붙이지 않는다 ·
          🔵 기대 = 🔴 0 · 🟡 0(✅ 드라이런 — 골든 옵션이 없어 R3 · G1 이 돌지 않는다 · 🔴 --golden-prefix · --goldens 를 더하지 않는다 — 더하면 골든 표 0행을 🔴 로 본다).
   ① (단계 8 — 새로 쓰기) 아래 «① 머리 복사 상자» 두 줄(섹션 머리 · 화면 ID) + «바뀐 파일:» + r16f_ns.txt 코드 블록(덧붙이기 꼴) + «커밋 목록:» + r16f_log.txt 코드 블록(덧붙이기 꼴) · (0단계 계약 줄 «출력 없음» · 시작 기준이 511 이 아니면 그 까닭 한 줄을 커밋 목록 코드 블록 뒤에 — 확인한 사실만 · 모르면 `까닭 미상`) ·
      C4r6c1-2 — 저장 뒤 ① 두 코드 블록이 비지 않았고 줄 수 = r16f_ns.txt · r16f_log.txt 줄 수인지 본다(비면 내지 않는다 · 사전검사 ② R9 도 본다) → 채팅 «R16f 단계 8 끝»
      ┌── ① 머리 복사 시작(다음 줄부터 · 2줄)
## ① 구현한 화면 ID · 바뀐 파일 · 커밋
화면 ID: O-04 — 온보딩 마무리 ② 서약 칸의 결과 문장(통과한 서약 슬롯을 떠날 때까지 남김)
      └── ① 머리 복사 끝(이 줄 앞까지)
   ② (단계 9 — 덧붙이기) 섹션 머리 «## ② 자체 점검 12항 · 정적 묶음 · 명령 출력» 한 줄 + 자체 점검 10항(머리는 «12항») — 아래 복사 상자 10줄을 한 글자도 바꾸지 않고 붙인 뒤 « [x] ( )» 괄호 안만 채운다(코드에 실제로 있는 것만 · 10줄 그대로인지 «10항 줄 수» 출력으로 확인 · 🔴 코드 블록으로 감싸지 않는다 ·
     꼴 = «N. <prompt 글자> [x] ( )» — [x] 는 글자 뒤 · C4r6c2-6 · C4r7b-1 · C4r8a-3 — 괄호의 근거 테스트 번호 = 그 낱말을 **단언하는** 테스트와 1:1(남긴 칸 = KP-01 · 07 · 11 · ③④⑤ 빠짐 = KP-02 · 들어올 때 통과 = KP-03 · 통과 아님 = KP-04 · 빌더 null = KP-09)):
      붙일 괄호(글자 그대로 · 🔴 8 · 9 · 10번 = 이 카드 범위 안):
        1번 = «정적 T16 — 허용 밖 import 0줄 · 새 import 0 · pubspec 무변경(T18)»
        2번 = «산술 0 — 판정 = 슬롯 유무 · 통과 상태 · 이름 하나(T06 · T09) · 더한 lib 줄에 길이·정렬·차례 숫자 0(T10 · T22)»
        3번 = «DateTime.now 0 — 이 카드 시계 0(더한 lib 줄 29 · T04 · T10)»
        4번 = «손익 숫자 0 — 홈·알림·위젯 무변경(T18)»
        5번 = «이 카드 범위 밖(알림 = R14)»
        6번 = «이 카드 범위 밖(DND UI = M9)»
        7번 = «이 카드 범위 밖(워치독 = R14b)»
        8번 = «시크릿 입력 0 · 입력 위젯 0 · 저장 0 — 남기는 것은 서약 칸 하나(T06) · 생체·셀프테스트·복구 카드 칸은 통과하면 빠짐(KP-02)»
        9번 = «건너뛰기 0 · 단계 열림 = 엔진 — 남긴 칸은 통과한 단계의 칸뿐(KP-03 · KP-04) · 해외주식 항목 0 · 검증 문구 무변경(T05)»
        10번 = «삽입 자리 그대로 — 슬롯 빌더에 이름만 넘김(T30) · 빌더 null = 칸 0(KP-09) · 킬스위치 자리 무변경(T18)»
      ┌── 복사 시작(다음 줄부터 · 10줄)
 1. `ui_shell`이 `domain_contracts`·`flutter`·`flutter_riverpod` 외를 import하지 않는가 [x] ( )
 2. 화면 코드에 산술이 없는가 — 편차%p·진행률·경과 시간·D-day·건수 합계를 내가 만들지 않았는가 [x] ( )
 3. `DateTime.now()` 기반 카운트다운이 없는가 (신뢰 시각은 서버 값) [x] ( )
 4. 5탭에 수익률 탭이 없는가 / 홈·F-01·위젯의 손익 숫자가 0개인가 [x] ( )
 5. 알림 등급을 화면이 재분류·재정렬·재묶기하지 않는가 / 정상일 때 조용한가 [x] ( )
 6. DND UI가 P0를 끌 수 있게 보이지 않는가 [x] ( )
 7. 워치독 키·슬러그·ping URL이 화면·로그·PR 어디에도 없는가 [x] ( )
 8. 시크릿 입력을 `SecretField` 삽입으로만 처리했는가 / 자체 입력 위젯·임시 저장·확인 필드가 없는가 [x] ( )
 9. 온보딩에 «건너뛰기» 경로나 «해외주식» 항목이 없는가 / 검증 실패 문구를 의역하지 않았는가 [x] ( )
10. 🔒 삽입 자리(킬스위치·게이트·마법사)를 직접 구현하지 않았는가 / 앱 잠금 중에도 킬스위치 진입이 살아 있는가 [x] ( )
      └── 복사 끝(이 줄 앞까지 — « [x] ( )» 를 뺀 글자는 prompt_M8.md 173~182행과 같습니다)
      🔴 빈 줄 **정확히 한 줄**(C4r15c-6 · C4r9c-2 · 사전검사 ② R8 이 🟡 로 본다) — ② 복사 상자 10줄 바로 뒤에 빈 줄을 하나만 두고 아래 «10항 줄 수» 상자를 붙인다 · 저장 뒤 «10.» 줄 다음 한 줄만 빈 줄인지 본다(두 줄이면 하나 지운다).
      10항 줄 수 — ② 복사 상자를 괄호까지 채운 글을 저장소 밖 파일($env:TEMP\r16f_box2.txt · 편집기 도구 = 단계 8 의 절대 경로로 · UTF-8 BOM 없음)에 저장 → (Get-Content -Encoding UTF8 $env:TEMP\r16f_box2.txt).Count → 출력 한 줄을 아래 «10항 줄 수» 상자 글자 틀 그대로(코드 블록 하나 · 명령 줄은 붙이지 않는다 · 기대 10):
      ┌── 10항 줄 수 복사 시작(다음 줄부터 · 4줄)
10항 줄 수:
```
<출력 한 줄>
```
      └── 10항 줄 수 복사 끝(이 줄 앞까지)
      이어서(차례 그대로 · 저장소 뿌리에서):
      ⓐ «정적 묶음 출력:» 한 줄(편집기 · 🔴 그 줄 뒤에 울타리·빈 블록을 쓰지 않는다 — 블록은 다음 AppendAllText 한 줄이 짓는다 · C4r8a-6) → build\r16f_static_out.txt 전부(덧붙이기 꼴 — 코드 블록 하나 · 30줄 묶음 출력 그대로)
      ⓑ ⓡ·ⓗ(C4r9a-1 — 🔴 둘째 줄은 손으로 쓰지 않는다): 머리 «ⓡ = T20 출력:» 한 줄만 편집기로 → 둘째 줄 = 아래 명령 한 줄이 정적 출력 파일의 «## T20» 다음 줄을 꺼내 덧붙인다 → 머리 «ⓗ = T21 출력:» 한 줄만 편집기로 → 둘째 줄 = 아래 둘째 명령 한 줄(«## T21» 다음 줄)(ASCII 명령 · 출력 없음이 정상):
         [IO.File]::AppendAllText("$env:TEMP\R16f-Bob-O04P_submit.md", ((Get-Content -Encoding UTF8 build\r16f_static_out.txt | Select-String -SimpleMatch '## T20 ' -Context 0,1).Context.PostContext[0] + "`n"), (New-Object Text.UTF8Encoding($false)))
         [IO.File]::AppendAllText("$env:TEMP\R16f-Bob-O04P_submit.md", ((Get-Content -Encoding UTF8 build\r16f_static_out.txt | Select-String -SimpleMatch '## T21 ' -Context 0,1).Context.PostContext[0] + "`n"), (New-Object Text.UTF8Encoding($false)))
      ⓒ «테스트 파일별:» = 머리 한 줄은 편집기로 · 한 줄은 출력 파일 r16f_t_kp.txt 끝 줄을 아래 AppendAllText 한 줄로(손으로 다시 치지 않는다 · 줄 앞에 파일 이름·«:» 접두 0 — C4r16a-6 · flutter test 끝 줄 글자 그대로):
         [IO.File]::AppendAllText("$env:TEMP\R16f-Bob-O04P_submit.md", ((Get-Content -Encoding UTF8 $env:TEMP\r16f_t_kp.txt | Select-Object -Last 1) + "`n"), (New-Object Text.UTF8Encoding($false)))
      ⓓ ② 맨 끝 = check:labels 한 줄(🔴 필수 · C4r6c2-5) — 아래 상자 한 줄을 편집기로 **글자 그대로**(<L_APPS> 자리표시 그대로 · 숫자를 쓰지 않는다 · melos 를 끊었으면 상자 줄 끝 «통과» 뒤에 « · melos 끊음» 만 더한다) → 바꿔 넣기 한 줄(ASCII · 같은 명령으로 다시 센 수를 넣는다 · C4r9a-2):
      ┌── check:labels 줄 복사 시작(다음 줄부터 · 1줄)
check:labels = main 원래 🔴(apps/** <L_APPS>줄 · ui_shell 0줄) — Git Bash 로 check_labels.sh 를 따로 돌려 셈 · test:contracts 대신 check:boundaries · domain_contracts dart test 통과
      └── check:labels 줄 복사 끝(이 줄 앞까지)
      🔵 위 «check_labels 직접» 이 종료 0 · [FAIL] 0 이면(main 이 고쳐짐) 위 상자 대신 아래 한 줄(같은 바꿔 넣기 한 줄이 <L_APPS> 를 0 으로 바꾼다 · N9 그대로 통과):
      ┌── check:labels 통과 줄 복사 시작(다음 줄부터 · 1줄)
check:labels = 통과(apps/** <L_APPS>줄 · ui_shell 0줄) — Git Bash 로 check_labels.sh 를 따로 돌려 셈(종료 0 · [FAIL] 0 — main 이 고쳐짐)
      └── check:labels 통과 줄 복사 끝(이 줄 앞까지)
         $n = (Get-Content -Encoding UTF8 build\r16f_labels.txt | Select-String -SimpleMatch '/apps/' | Measure-Object).Count; $s = [IO.File]::ReadAllText("$env:TEMP\R16f-Bob-O04P_submit.md", [Text.Encoding]::UTF8); [IO.File]::WriteAllText("$env:TEMP\R16f-Bob-O04P_submit.md", $s.Replace('<L_APPS>', [string]$n), (New-Object Text.UTF8Encoding($false)))
         ← 출력 없음이 정상 · 🔴 이 한 줄 말고 그 수를 손으로 쓰거나 고치지 않는다 · 🔵 «S05 결과:» 상자 없음(위 «보고 규칙») → 채팅 «R16f 단계 9 끝»
   ③ (단계 10 — 덧붙이기) 섹션 머리 «## ③ 스크린샷 서술 · 골든 표» 한 줄 + 아래 복사 상자 3줄을 글자 그대로(스크린샷 서술 2줄 · 골든 줄 1줄 — C4r15a-1 · C4r16a-5 · 상태 이름을 감싼 «» · «=» 앞뒤 띄어쓰기까지 한 글자도 바꾸지 않는다 · 줄을 나누거나 합치지 않는다 · 색·테마 낱말 0(사전검사 R2) · «$index» = 받은 차례 순번 · 🔴 코드가 이 차례와 다르면 제출하지 말고 멈춤):
      ┌── ③ 복사 시작(다음 줄부터 · 3줄 · 줄 머리 빈칸 0)
«O-04 통과한 서약 칸 남음» = Padding(Key('o04-headline')) → 단계마다 Padding(ValueKey<String>('o04-stage-$index')) → Row(아이콘 → 제목) → 게이트 Row(ValueKey<String>('o04-gate-$index') · 있을 때) → 글 줄 → 기대치 글(있을 때) → Padding(ValueKey<String>('o04-slot-$index')) → place(slot)(slot = 그 단계의 slotId · null 이면 남긴 이름) → 링크(있을 때) → 동작(있을 때)
«O-04 남긴 칸 없음» = 지금과 같음(slotId 가 있는 단계에만 Padding(ValueKey<String>('o04-slot-$index')))
골든 표 = 없음(새 PNG 0 · 기존 100장 무변경 — 정적 T26 0줄 · T27 100)
      └── ③ 복사 끝(이 줄 앞까지)
   ④ 섹션 머리 «## ④ 질문 목록» 한 줄 + «없음» 한 낱말(🔴 질문 행을 썼을 때만 «없음» 대신 r16f_q.txt 의 «+|» 로 시작하는 줄 전부를 덧붙이기 꼴 코드 블록 하나로 · 줄머리 «+» 까지 출력 그대로 · 손으로 만들지 않는다)
   ⑤ 섹션 머리 «## ⑤ 추측한 것 목록» 한 줄 + 추측한 것 = O04P_questions.md 새 A 행 전부 — 번호로(🔴 없으면 정확히 «없음» 한 낱말 · 기대 = «없음»)
      ┌── 시작·끝 복사 시작(다음 줄부터 · 1줄)
flutter test: 시작 기준 <N> → 끝 <packages/ui_shell 의 flutter test 끝 줄 그대로>
      └── 시작·끝 복사 끝(이 줄 앞까지 · 끝 자리 = 시각·«+수»·«All tests passed!» 까지 끝 줄 그대로 · 사전검사 R5)
   (+ flutter test 한 줄 — 위 상자의 글자 틀 그대로(<N> = 시작 기준 **숫자만**(«+» 없이 — 예 511 · 사전검사 R5) · 끝 자리 = Get-Content -Encoding UTF8 $env:TEMP\r16f_t_all.txt | Select-Object -Last 1 로 이 단계에서 화면에 띄워 그대로 옮긴다 · 기대 M = N + 23 · 다르면 그 위 한 줄에 «까닭:» + 테스트 파일별 끝 줄) → N5 ⓑ → N1 · N9 · N10 · N6 · N8 · N3 → 채팅 두 줄)
````

---

## 3-1. 받아야 하는 것

- 브랜치 `ui/m8-o04-kept-slot` · 커밋 권장 2 · lib 기존 1파일(`onboarding/onboarding_finish.dart` «29 1» · 새 lib 0 · 지운 줄 1) · 라벨 0 · 주입 0 · 배럴 0 · PNG 0 · test 새 1(`onboarding_finish_kept_test.dart` 391줄 · «+23») · 질문 행 0(기대) · 🔴 기존 테스트·`shell_fakes.dart`·PNG 100·`labels.dart`·`ui_shell.dart`·`shell_providers.dart`·`domain_contracts`·`ui_safety`·조립 앱 무변경 · 🔴 «정확히 N» = 라벨 37 · 배럴 23 · 주입 23 · PNG 100(무변경).

## 4. 받은 뒤 Claude에게 보낼 문장(한 줄)

```
R16f-Bob-O04P 결과: 브랜치 ui/m8-o04-kept-slot 푸시됨 — PR 만들고 병합 검사하고 질문 반영해줘
```

## 5. 주의

- **5분 눈 검사**(남긴 칸 몫): 남길 이름이 하나뿐인지(`_keepable` · `OnboardingSlotIds.` 한 줄) · 생체·셀프테스트·복구 카드 이름이 lib 에 없는지 · 키·자리·감싸는 위젯을 바꾸지 않았는지(`o04-slot-` 한 줄 · `place(slot)` 한 줄) · `static final`(떠나도 남음) · `GlobalKey` · `KeepAlive` · `setState` 더하기 · `Scrollable` · 셸 글자(`ShellLabels.` · `Text('…')`) · 단계 차례 숫자(`_kept[1]` · `i == 1`) · `clear()` · 새 Provider · 기존 테스트·`shell_fakes.dart`·PNG 손대기.
- 🔵 C4 눈 검사(테스트가 일부만 증명): 여섯 자리가 «■ 화면» 글자 그대로인지(T04 «29 1» · T05 한 줄) · `StateSlot` 이 결과 글자를 **State 에만** 들고 있는지(위젯 칸·바깥 변수로 옮기면 KP-01 이 «같은 State»를 못 본다 — N7 첫 줄과 같이 본다).
- 🔵 C4 사람 grep(여섯 다 출력 0 이어야 · 🔴 반드시 돌린다): `git grep -nE "findsWidgets|findsAtLeast" -- packages/ui_shell/test/onboarding_finish_kept_test.dart` · `git grep -nE "Function\(WidgetTester [A-Za-z_]*\)\?" -- packages/ui_shell/test/onboarding_finish_kept_test.dart` · `git grep -nE "isNotNull\)" -- packages/ui_shell/test/onboarding_finish_kept_test.dart` · `git grep -nE "whereType<|\.forEach\(\(" -- packages/ui_shell/test/onboarding_finish_kept_test.dart` · `git grep -nE "^\s+if \(" -- packages/ui_shell/test/onboarding_finish_kept_test.dart`(C4r8a-1) · `git grep -nE "for \(final \(String|c\.\$[0-9]" -- packages/ui_shell/test/onboarding_finish_kept_test.dart`(C4r9a-9) · 🔵 테스트 파일 = 카드 글자 그대로인지 `git diff` 로 카드 견본과 대조(C4r8a-9 · C4r6c2-10).
- 🔴 **병합 검사에서 한 번 더(통합 담당)** — 실 조립 시험(side-session-notes `local_e2ebb195-a278-49fe-8066-fe08265c96b4\r292\tmp_r292_real_test.dart` · 앱 `test/app` 에 잠깐 두고 돌린다 · 커밋 금지)의 ⓐ 로 «② 만 남고 ③④⑤ 는 빠진다» 를 다시 본다 — 조립 시제품 실측 = ② 저장 뒤 «서약 첫 판을 저장했습니다.» + 서약 세 줄이 ⑤ 를 마칠 때까지 그 칸에 남고(저장 칸 · 버튼 0) ③ 칸이 바로 열림 · ③ 통과 = 칸 0(생체 물음 1번) · ④ 통과 = 칸 0(원장 실행 기록 1행 · 단계 줄 «통과 349/전체 349») · ⑤ 통과 = 칸 0(입력 칸 0 · 복구 코드 화면에 0 · 단계 줄 «복구 카드를 발급했습니다 …») · +1 통과(2026-12-01 · 드라이런 구현 위 · 시험 파일은 잠깐 두고 지움 · 커밋 0)
- 🔵 C4 검사 환경(카드 밖 · C4 워크플로 몫 · «C4 공통 체크리스트» 1~4 · C4r16c-3): 기존 worktree 꺼내 쓰기 금지 — 새로 `worktree add` · 끝에 `worktree remove` · 시작 때 자기 `dart` · `flutter_tester` PID 목록을 남기고 끝에 대조 · 변이 대본 = `if __name__ == '__main__':` 가드 · `py -3 -m py_compile` · 🔴 변이를 `timeout` 으로 감싸지 않는다 · 끝나면 lib 파일 `cmp` · check:labels apps 수 재실측 필수 · ② ⓡ · ⓗ 둘째 줄 ↔ 정적 블록 T20 · T21 줄 글자 대조 · 발주 글 숫자(바뀐 파일 «2줄» · 커밋 «2» · 테스트 «+23»)는 이 카드 «드라이런:» 줄 · `git diff --name-status` 기대 줄에서 grep 한 변수로 채우고 앞 회차 숫자 잔재 0 을 assert · N7 대조 = «기대 이상»(«if (» 만 정확히 0). 반려 시 재제출 = 전체판 + 상자(R12c 조문).
- 🔴 **R16f 병합 기록 할 일(통합 담당)**: `packages/ui_shell/README.md`(`flutter test` 534 · «정확히 N» 무변경 · R16f 한 줄) · 12 §3 R16 표 `R16f` 행 🏁 · 12 §6 큐 · 01 §8 미결 265 ⓐ 🏁 · 미결 332(계약 주석 예외 한 줄 — 다음 계약 창) · `send/README.md` 표 · 질문 파일 머리말 · 04 §9-5 에 «② 통과 뒤 서약 칸은 화면을 떠날 때까지 남는다(③④⑤ 는 빠진다)» 한 줄 · `ui_safety` `pledge_panel.dart` 머리 주석의 «품은 화면이 자리째 빼면 이 줄도 같이 빠진다 = 미결 265» 글자(Claude · 낡음).
- 🔵 체험 고지: 병합 뒤 실기기 O-04 에서 ② 를 저장하면 «서약 첫 판을 저장했습니다.» 와 서약 세 줄이 남고 ③ 칸이 바로 열린다 · ③④⑤ 는 지금처럼 통과하면 칸이 빠지고 단계 ✓ 만 남는다(결함 아님 — 일부러).
- 범위 고지: 01 §8 미결 265 ⓐ(이 카드) · ⓒ(`M5-1` 발동 접수증 — Claude · R319) · 332(계약 주석) · ③④⑤ 의 끝난 모습 = 이 카드 밖.

## 6. R16·R16e 이월 반영 — R16e «6» 과 같은 표(M8 셸 · 🔴 이 카드 자급 — 앞 카드 견본을 가리키지 않는다)

| 항목 | 이 카드에 반영한 자리 | 반영 안 함 · 남은 몫 |
|---|---|---|
| R16e 꼴 전부(0~6 절 · 쓰기 단계 · 저장 파일 세 번 · N1~N10 · 사전검사 두 번 · check:labels `<L_APPS>` · ⓡ · ⓗ 명령 줄) | 본문 전체 · 쓰기 단계 10 답 | 골든 절 · dy · N4 · 골든 표 = 새 PNG 0 이라 뺌(기록) |
| 🆕 새 PNG 0 카드의 첫 꼴 | 사전검사 ② 에 골든 옵션 없음 · ③ = 서술 2줄 + «골든 표 = 없음» · ④ = «없음» · N10 = 8 · 커밋 둘 | 12 §3 공통 조문 후보(다음 카드가 또 이 꼴이면) |
| 견본 = 테스트 파일 전문(덩어리 A · B) — 바꿔 쓰기 여지 0 | 규칙 10 · «■ 테스트 최소 목록» · 보고 규칙 C4r6c2-10 | — |
| 🆕 결과를 State 에만 든 가짜 칸(빈 상자 슬롯으로는 상태가 이어지는지 못 본다) | 규칙 10 · `StateSlot` · KP-01 `same(before)` | — |
| C4r9b-2 N7 «기대 수 = 최소» | «■ 제출» N7 머리 | 12 §3 공통 조문 |
| C4r9b-4 경우 이름 = 견본 글자 그대로 | 규칙 10 | — |
| C4r9a-1 · -2 ⓡ · check:labels 수 = 명령 | «■ 제출» ② ⓑ · ⓓ · N5 ⓑ · N9 | (사전검사 ② R6 · R7) |
| C4r9a-5 새 테스트 파일 주석 ASCII | 규칙 10 · 15 · 정적 T23 | — |
| C4r9a-9 경우 루프 = 이름 붙은 레코드 | 규칙 10 · «5» C4 사람 grep 여섯째 | — |
| C4r8a-1 · -9 if 0 · 가짜 글자 그대로 | 정적 T25 · N7 끝 줄 · «5» 다섯째 | — |
| C4r7a-8 · C4r7b-4 · C4r7c-5 쓰기 단계 | «■ 쓰기 단계» 10 답 · §2 7번 | — |
| C4r7b-3 발송 전 Bob 폴더 `git status` | §2 2번(Bob 폴더 = `ui/m8-h01-hold-banner` `8f681f8a` · 0단계 `fetch --prune` + `checkout --no-track -b`) | 발송 체크리스트 |
| C4r16a-1 블록마다 shownTexts · C4r16a-5 · -6 | KP-01 shownTexts == 받은 글자 + 결과 · ③ 견본 · ② ⓒ | C4r16a-4(골든 dy) = 해당 없음 |
| C4r16b-1 · -5 T20 · T21 대조 · test:contracts 5분 | N5 · 규칙 12 | — |
| C4r15c-1 «부재 쪽» 양성 기준점 | KP-03 · 08 · 09 · 12 | — |
| 🔴 «정확히 N»(R16e 선례 · 이 카드 = 무변경) | 정적 T13 «:37» · T14 23 · T15 23 · T27 100 | R16f 병합 기록이 `ui_shell/README.md` 시험 수를 고친다 |
| R15c 정적 Q37 «state 비교 0» | 확인 ⑤ · T09 «정확히 2»(예외 하나) | — |
| 계약 «`ui_shell` 은 이름을 해석하지 않는다» | 확인 ① · T06 «정확히 1» · T12 0 | 01 §8 미결 332(주석 한 줄 · Claude) |
| prompt «이긴다» | 13항(④ · ⑤ = 해당 없음 · ⑧ · ⑬ = 그대로 지킨다) | 07 §7 정정 표식 후보 = 기록만 |
