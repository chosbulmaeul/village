-- 건물 기능: 하늘 우체국 편지 + 기억의 집(오늘 기일인 아이들) + 건물 자리 보호

-- ① 하늘 우체국 편지
create table if not exists public.letters (
  id uuid primary key default gen_random_uuid(),
  to_name text not null check (char_length(to_name) between 1 and 12),
  from_name text not null default '' check (char_length(from_name) <= 12),
  body text not null check (char_length(body) between 1 and 500),
  hidden boolean not null default false,
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists letters_recent_idx on public.letters (created_at desc) where not hidden;
alter table public.letters enable row level security;
drop policy if exists "read letters" on public.letters;
create policy "read letters" on public.letters for select to anon, authenticated using (not hidden);
drop policy if exists "add letter" on public.letters;
create policy "add letter" on public.letters for insert to authenticated with check (owner = auth.uid());
drop policy if exists "delete own letter" on public.letters;
create policy "delete own letter" on public.letters for delete to authenticated using (owner = auth.uid());
drop policy if exists "admin read letters" on public.letters;
create policy "admin read letters" on public.letters for select to authenticated using (public.is_admin());
drop policy if exists "admin update letters" on public.letters;
create policy "admin update letters" on public.letters for update to authenticated using (public.is_admin()) with check (public.is_admin());
grant select on public.letters to anon, authenticated;
grant insert, delete on public.letters to authenticated;
grant update (hidden) on public.letters to authenticated;

-- 편지도 한 시간에 5통까지
create or replace function public.guard_rate() returns trigger language plpgsql security definer set search_path = public as $$
declare lim int; recent int;
begin
  if auth.uid() is null then return new; end if;
  lim := case tg_table_name when 'candles' then 60 when 'guestbook' then 15 when 'photos' then 10 when 'letters' then 5 else 10 end;
  execute format('select count(*) from public.%I where owner = $1 and created_at > now() - interval ''1 hour''', tg_table_name)
    into recent using auth.uid();
  if recent >= lim then raise exception '잠시 후에 다시 해주세요'; end if;
  new.owner := auth.uid();
  return new;
end $$;
drop trigger if exists guard_rate on public.letters;
create trigger guard_rate before insert on public.letters for each row execute function public.guard_rate();

-- 편지도 신고할 수 있게
alter table public.reports drop constraint if exists reports_target_table_check;
do $$ begin
  alter table public.reports add constraint reports_target_chk check (target_table in ('stones', 'guestbook', 'photos', 'letters'));
exception when duplicate_object then null; end $$;

-- ② 기억의 집: 오늘(한국 날짜) 기일인 아이들
create or replace function public.today_stones() returns setof public.stones language sql stable security invoker set search_path = public as $$
  select * from public.stones
  where not hidden
    and extract(month from passed_on) = extract(month from (now() at time zone 'Asia/Seoul'))
    and extract(day from passed_on) = extract(day from (now() at time zone 'Asia/Seoul'))
  order by created_at desc limit 60;
$$;
grant execute on function public.today_stones() to anon, authenticated;

-- ③ 광장 마을 건물 자리에는 추모비를 못 세워요 (화면 검사와 같은 값)
create or replace function public.guard_stone() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if (select count(*) from public.stones where owner = auth.uid() and not example) >= 2 then
    raise exception '추모비는 한 사람당 2개까지 세울 수 있어요';
  end if;
  if new.zone = 0 then
    if sqrt(new.x * new.x + new.z * new.z) < 8 then raise exception '광장에는 세울 수 없어요'; end if;
    if sqrt(new.x * new.x + new.z * new.z) > 33 then raise exception '마을 끝이라 세울 수 없어요'; end if;
    if sqrt(power(new.x + 11.5, 2) + power(new.z + 11.5, 2)) < 5
       or sqrt(power(new.x - 11.5, 2) + power(new.z + 11.5, 2)) < 4.3
       or sqrt(power(new.x + 11.5, 2) + power(new.z - 11.5, 2)) < 4.5
       or sqrt(power(new.x + 27, 2) + power(new.z + 14, 2)) < 3.3
       or sqrt(power(new.x + 27, 2) + power(new.z - 14, 2)) < 3.3 then
      raise exception '건물 자리에는 세울 수 없어요';
    end if;
  else
    if sqrt(new.x * new.x + new.z * new.z) < 7 then raise exception '마을 입구에는 세울 수 없어요'; end if;
    if abs(new.x) > 73 or abs(new.z) > 73 then raise exception '마을 끝이라 세울 수 없어요'; end if;
    if sqrt(power(new.x + 13, 2) + power(new.z + 13, 2)) < 5 then raise exception '건물 자리에는 세울 수 없어요'; end if;
  end if;
  if exists (select 1 from public.stones s where s.zone = new.zone and not s.hidden
             and sqrt(power(s.x - new.x, 2) + power(s.z - new.z, 2)) < 1.6) then
    raise exception '다른 추모비와 너무 가까워요';
  end if;
  new.owner := auth.uid(); new.example := false; new.hidden := false; new.img := null;
  return new;
end $$;
