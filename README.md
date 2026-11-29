# 촛불 마을

먼저 떠난 반려동물을 함께 기억하는 3D 웹 마을. 이용자는 가입 없이 무료, 수익은 장례식장·반려동물 업체 제휴(B2B)로.

- 사이트: https://chosbulmaeul.netlify.app
- 관리 화면: https://chosbulmaeul.netlify.app/admin.html (chosbulmaeul@gmail.com 메일 링크로 로그인)
- 영업용 데모(예시 업체 구역 보이기): https://chosbulmaeul.netlify.app/?demo=partner

## 계정 (홈페이지 사업과 분리)

| 무엇 | 어디 | 비고 |
|---|---|---|
| 메일 | chosbulmaeul@gmail.com | 모든 서비스 가입·관리자 로그인 |
| 코드 | GitHub 조직 `chosbulmaeul` / 저장소 `village` (공개) | 비밀 키 없음. 데이터 보호는 DB 규칙(RLS)이 함 |
| 호스팅 | Netlify (원종서's team, 프로젝트 `chosbulmaeul`) | main에 올리면 1분 안에 자동 반영 |
| 데이터베이스 | Supabase 프로젝트 `chosbulmaeul` (ref `wagwdnoqcvrumpjxypov`, 싱가포르) | 무료 플랜: 사진 전송 월 5GB |
| 예비 | Cloudflare(이메일 인증 안 됨), Vercel(가입만) | 쓰지 않음 |

페이지에 들어 있는 Supabase 키는 공개용(publishable)이라 괜찮아요. service_role 키는 절대 페이지나 저장소에 넣지 않아요.

## 파일

- `index.html` — 마을 전체 (three.js r128 + supabase-js 2.45.4)
- `admin.html` — 관리 화면 (신고·방명록·사진·편지·추모비 숨기기/되살리기, 통계)
- `vendor/three.min.js`, `img/` (콩이 사진, 카톡 미리보기 og.jpg, 아이콘)
- `supabase/*.sql` — DB 구조. 새 프로젝트에 다시 만들 때 순서대로 SQL 편집기에서 실행:
  `schema.sql` → `admin.sql` → `zones.sql` → `buildings.sql` → `ceremonies.sql` → `rooms.sql` → `rooms_fix.sql`
  (실행 후 Authentication에서 Anonymous sign-ins 켜기, URL Configuration의 Site URL/Redirect 설정)

## 지금 있는 기능

- **마을**: 촛불 광장 마을 + 테마 마을 6곳(햇살 들판·은하수 언덕·호수·숲속·눈꽃·노을 바닷가, 각 150m). 처음엔 4곳만 열리고 전체 추모비 100/300/600개에 나머지 열림(`UNLOCK`)
- **추모비**: 원하는 자리에 세우기(한 사람 2개), 사진, 촛불, 방명록, 추억 사진, 신고(3명이면 자동 숨김), 공유 링크 `#s-<id>`
- **건물**: 기억의 집(오늘 기일·새로 온 아이·다가오는 추모식), 하늘 우체국(편지), 쉼터 카페, 무지개 아파트, 마을마다 랜드마크
- **무지개 아파트**: 추모비 주인이 "우리 아이 방"을 만들고 초대 링크 `#r-<코드>`로 가족만 입장, 가족 대화 저장, 쓰다듬기. 예시: 콩이네 방
- **온라인 추모식**: 날짜·시간 정해 초대 링크 `#c-<id>`, 진행 중 등불, 다 함께 1분 묵념, 캘린더 파일
- **같이 있기**: 같은 마을(방) 사람만 보임, 말풍선 채팅, 이름 눌러 귓속말·말 숨기기, 감정표현, 욕설 ♡ 처리
- **화면**: 첫 방문 큰 버튼 두 개(추모비 세우기 / 둘러보기), 메뉴 하나로 정리, 두 손가락 확대·축소

## 다음에 할 일 (2026-11-30 기준)

1. 기능 추가보다 **진짜 사용자 반응 확인**: 펫로스 커뮤니티 소개, 지인 5명 써보기, 장례식장 2~3곳 데모
2. 반응이 오면: 장례식장용 QR 카드·추모비 대신 세워주기, 카카오 로그인 + 기일 알림, 개인정보처리방침
3. 방향 메모: 일반 반려 커뮤니티보다 "추모관 + 펫로스 커뮤니티". 나중에 아파트에 "지금 함께 사는 아이 방"으로 넓히기

## 시험 데이터 정리 방법

시험용으로 만든 추모비는 Supabase SQL 편집기에서 이름으로 지우면 방·방명록·촛불·추모식이 함께 지워져요.
예: `delete from public.stones where name = '시험이름';`
