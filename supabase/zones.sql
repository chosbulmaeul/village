-- 마을 넓히기: 광장 마을(0) + 테마 마을 1~6. 테마 마을은 150m x 150m (가로세로 ±75)
alter table public.stones add column if not exists zone smallint not null default 0;
do $$ begin
  alter table public.stones add constraint stones_zone_chk check (zone between 0 and 6);
exception when duplicate_object then null; end $$;

-- 자리 범위: 예전에는 ±34였는데 넓은 마을용으로 ±80까지
alter table public.stones drop constraint if exists stones_x_check;
alter table public.stones drop constraint if exists stones_z_check;
do $$ begin
  alter table public.stones add constraint stones_xz_chk check (x between -80 and 80 and z between -80 and 80);
exception when duplicate_object then null; end $$;
create index if not exists stones_zone_idx on public.stones (zone) where not hidden;

create or replace function public.guard_stone() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;   -- 관리자(SQL 편집기)가 넣을 때는 검사 안 함
  if (select count(*) from public.stones where owner = auth.uid() and not example) >= 2 then
    raise exception '추모비는 한 사람당 2개까지 세울 수 있어요';
  end if;
  if new.zone = 0 then
    if sqrt(new.x * new.x + new.z * new.z) < 8 then raise exception '광장에는 세울 수 없어요'; end if;
    if sqrt(new.x * new.x + new.z * new.z) > 33 then raise exception '마을 끝이라 세울 수 없어요'; end if;
  else
    if sqrt(new.x * new.x + new.z * new.z) < 7 then raise exception '마을 입구에는 세울 수 없어요'; end if;
    if abs(new.x) > 73 or abs(new.z) > 73 then raise exception '마을 끝이라 세울 수 없어요'; end if;
  end if;
  if exists (select 1 from public.stones s where s.zone = new.zone and not s.hidden
             and sqrt(power(s.x - new.x, 2) + power(s.z - new.z, 2)) < 1.6) then
    raise exception '다른 추모비와 너무 가까워요';
  end if;
  new.owner := auth.uid(); new.example := false; new.hidden := false; new.img := null;
  return new;
end $$;

-- 촛불 수에 마을 번호를 같이 (내가 있는 마을 것만 불러오도록)
drop view if exists public.candle_counts;
create view public.candle_counts with (security_invoker = true) as
  select c.stone_id, coalesce(s.zone, -1)::smallint as zone, count(*)::int as n
  from public.candles c left join public.stones s on s.id = c.stone_id
  group by c.stone_id, s.zone;
grant select on public.candle_counts to anon, authenticated;

-- 마을마다 추모비 수 (마을 이동 목록에 표시)
create or replace view public.zone_counts with (security_invoker = true) as
  select zone, count(*)::int as n from public.stones where not hidden group by zone;
grant select on public.zone_counts to anon, authenticated;
