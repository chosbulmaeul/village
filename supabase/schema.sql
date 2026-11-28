-- 촛불 마을 데이터베이스 구조
-- 이용자는 가입 없이 "익명 로그인"으로 들어와요. auth.uid()가 그 사람의 보이지 않는 아이디예요.

-- ① 추모비
create table if not exists public.stones (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 12),
  passed_on date not null check (passed_on <= current_date + 1),
  kind text not null default 'dog' check (kind in ('dog', 'cat', 'rabbit')),
  fur text not null default '#f5f1ea' check (fur ~ '^#[0-9a-fA-F]{6}$'),
  img text check (img is null or img in ('kongi')),
  photo_path text check (photo_path is null or char_length(photo_path) < 200),
  x real not null check (x between -34 and 34),
  z real not null check (z between -34 and 34),
  example boolean not null default false,
  hidden boolean not null default false,
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);

-- ② 방명록
create table if not exists public.guestbook (
  id uuid primary key default gen_random_uuid(),
  stone_id uuid not null references public.stones(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 12),
  body text not null check (char_length(body) between 1 and 200),
  hidden boolean not null default false,
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);

-- ③ 추억 사진
create table if not exists public.photos (
  id uuid primary key default gen_random_uuid(),
  stone_id uuid not null references public.stones(id) on delete cascade,
  path text not null check (char_length(path) < 200),
  caption text not null default '' check (char_length(caption) <= 30),
  hidden boolean not null default false,
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);

-- ④ 촛불 (stone_id가 비어 있으면 광장의 "모두의 촛불")
create table if not exists public.candles (
  id bigint generated always as identity primary key,
  stone_id uuid references public.stones(id) on delete cascade,
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);

-- ⑤ 신고
create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  target_table text not null check (target_table in ('stones', 'guestbook', 'photos')),
  target_id uuid not null,
  reason text not null default '' check (char_length(reason) <= 200),
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);

create index if not exists guestbook_stone_idx on public.guestbook (stone_id, created_at desc);
create index if not exists photos_stone_idx on public.photos (stone_id, created_at desc);
create index if not exists candles_stone_idx on public.candles (stone_id);
create index if not exists candles_owner_idx on public.candles (owner, created_at desc);

-- 비석마다 촛불 수 (화면에서 한 번에 읽기용)
create or replace view public.candle_counts with (security_invoker = true) as
  select stone_id, count(*)::int as n from public.candles group by stone_id;

-- ⑥ 장난 방지 규칙 (서버에서 한 번 더 검사)
create or replace function public.guard_stone() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;   -- 관리자(SQL 편집기)가 넣을 때는 검사 안 함
  if (select count(*) from public.stones where owner = auth.uid() and not example) >= 2 then
    raise exception '추모비는 한 사람당 2개까지 세울 수 있어요';
  end if;
  if sqrt(new.x * new.x + new.z * new.z) < 8 then raise exception '광장에는 세울 수 없어요'; end if;
  if exists (select 1 from public.stones s where not s.hidden and sqrt(power(s.x - new.x, 2) + power(s.z - new.z, 2)) < 1.6) then
    raise exception '다른 추모비와 너무 가까워요';
  end if;
  new.owner := auth.uid(); new.example := false; new.hidden := false; new.img := null;
  return new;
end $$;
drop trigger if exists guard_stone on public.stones;
create trigger guard_stone before insert on public.stones for each row execute function public.guard_stone();

create or replace function public.guard_rate() returns trigger language plpgsql security definer set search_path = public as $$
declare lim int; recent int;
begin
  if auth.uid() is null then return new; end if;
  lim := case tg_table_name when 'candles' then 60 when 'guestbook' then 15 when 'photos' then 10 else 10 end;
  execute format('select count(*) from public.%I where owner = $1 and created_at > now() - interval ''1 hour''', tg_table_name)
    into recent using auth.uid();
  if recent >= lim then raise exception '잠시 후에 다시 해주세요'; end if;
  new.owner := auth.uid();
  return new;
end $$;
drop trigger if exists guard_rate on public.candles;
create trigger guard_rate before insert on public.candles for each row execute function public.guard_rate();
drop trigger if exists guard_rate on public.guestbook;
create trigger guard_rate before insert on public.guestbook for each row execute function public.guard_rate();
drop trigger if exists guard_rate on public.photos;
create trigger guard_rate before insert on public.photos for each row execute function public.guard_rate();
drop trigger if exists guard_rate on public.reports;
create trigger guard_rate before insert on public.reports for each row execute function public.guard_rate();

-- ⑦ 접근 규칙 (RLS): 누구나 보기, 로그인(익명 포함)한 사람만 쓰기, 자기 것만 고치기·지우기
alter table public.stones enable row level security;
alter table public.guestbook enable row level security;
alter table public.photos enable row level security;
alter table public.candles enable row level security;
alter table public.reports enable row level security;

drop policy if exists "read stones" on public.stones;
create policy "read stones" on public.stones for select to anon, authenticated using (not hidden);
drop policy if exists "add stone" on public.stones;
create policy "add stone" on public.stones for insert to authenticated with check (owner = auth.uid());
drop policy if exists "delete own stone" on public.stones;
create policy "delete own stone" on public.stones for delete to authenticated using (owner = auth.uid());

drop policy if exists "read guestbook" on public.guestbook;
create policy "read guestbook" on public.guestbook for select to anon, authenticated using (not hidden);
drop policy if exists "add guestbook" on public.guestbook;
create policy "add guestbook" on public.guestbook for insert to authenticated with check (owner = auth.uid());
drop policy if exists "delete guestbook" on public.guestbook;
create policy "delete guestbook" on public.guestbook for delete to authenticated
  using (owner = auth.uid() or exists (select 1 from public.stones s where s.id = stone_id and s.owner = auth.uid()));

drop policy if exists "read photos" on public.photos;
create policy "read photos" on public.photos for select to anon, authenticated using (not hidden);
drop policy if exists "add photo" on public.photos;
create policy "add photo" on public.photos for insert to authenticated
  with check (owner = auth.uid() and exists (select 1 from public.stones s where s.id = stone_id and s.owner = auth.uid()));
drop policy if exists "delete own photo" on public.photos;
create policy "delete own photo" on public.photos for delete to authenticated using (owner = auth.uid());

drop policy if exists "read candles" on public.candles;
create policy "read candles" on public.candles for select to anon, authenticated using (true);
drop policy if exists "add candle" on public.candles;
create policy "add candle" on public.candles for insert to authenticated with check (owner = auth.uid());

drop policy if exists "add report" on public.reports;
create policy "add report" on public.reports for insert to authenticated with check (owner = auth.uid());

-- ⑧ 사진 저장소: 누구나 보기, 올리기는 자기 폴더(아이디)에만, 5MB 이하 이미지
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

drop policy if exists "upload own photos" on storage.objects;
create policy "upload own photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "delete own photos" on storage.objects;
create policy "delete own photos" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and owner = auth.uid());

-- ⑨ 실시간 반영 (누가 비석을 세우거나 촛불을 켜면 다른 사람 화면에도 바로)
do $$ begin
  begin alter publication supabase_realtime add table public.stones; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.candles; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.guestbook; exception when duplicate_object then null; end;
end $$;

-- ⑩ 처음 보이는 비석 (콩이 + 예시)
insert into public.stones (id, name, passed_on, kind, fur, img, x, z, example, owner)
select * from (values
  ('00000000-0000-0000-0000-000000000001'::uuid, '콩이', date '2026-11-21', 'dog', '#f5f1ea', 'kongi', 15.5::real, 4.2::real, true, '00000000-0000-0000-0000-000000000000'::uuid),
  ('00000000-0000-0000-0000-000000000002'::uuid, '보리', date '2025-11-28', 'dog', '#3a332e', null, 4.2::real, 15.5::real, true, '00000000-0000-0000-0000-000000000000'::uuid),
  ('00000000-0000-0000-0000-000000000003'::uuid, '나비', date '2026-11-03', 'cat', '#f0e6d8', null, -14::real, 4.5::real, true, '00000000-0000-0000-0000-000000000000'::uuid),
  ('00000000-0000-0000-0000-000000000004'::uuid, '땅콩', date '2026-11-28', 'cat', '#e8a868', null, 4::real, -16::real, true, '00000000-0000-0000-0000-000000000000'::uuid),
  ('00000000-0000-0000-0000-000000000005'::uuid, '솜이', date '2026-11-24', 'rabbit', '#f4efe9', null, -3.8::real, 17.5::real, true, '00000000-0000-0000-0000-000000000000'::uuid)
) v(id, name, passed_on, kind, fur, img, x, z, example, owner)
where not exists (select 1 from public.stones where id = v.id);

-- ⑪ 테이블 사용 권한 (새 프로젝트는 자동으로 안 줘요. 실제 허용 범위는 위 RLS 규칙이 정해요)
grant usage on schema public to anon, authenticated;
grant select on public.stones, public.guestbook, public.photos, public.candles, public.candle_counts to anon, authenticated;
grant insert, delete on public.stones, public.guestbook, public.photos to authenticated;
grant insert on public.candles, public.reports to authenticated;
grant usage on all sequences in schema public to authenticated;
