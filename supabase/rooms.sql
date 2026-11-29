-- 무지개 아파트: 추모비마다 가족만 들어오는 "우리 아이 방"

create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  stone_id uuid not null unique references public.stones(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 20),
  invite text not null unique default substr(replace(gen_random_uuid()::text, '-', ''), 1, 20),
  is_demo boolean not null default false,
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);
create table if not exists public.room_members (
  room_id uuid not null references public.rooms(id) on delete cascade,
  uid uuid not null,
  name text not null default '' check (char_length(name) <= 12),
  created_at timestamptz not null default now(),
  primary key (room_id, uid)
);
create table if not exists public.room_messages (
  id bigint generated always as identity primary key,
  room_id uuid not null references public.rooms(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 12),
  body text not null check (char_length(body) between 1 and 300),
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists room_messages_idx on public.room_messages (room_id, created_at desc);

-- 이 방에 들어갈 수 있는 사람인지 (데모 방은 누구나)
create or replace function public.can_enter_room(r uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.rooms x where x.id = r and (x.is_demo or x.owner = auth.uid()))
      or exists (select 1 from public.room_members m where m.room_id = r and m.uid = auth.uid());
$$;
grant execute on function public.can_enter_room(uuid) to anon, authenticated;

alter table public.rooms enable row level security;
alter table public.room_members enable row level security;
alter table public.room_messages enable row level security;

drop policy if exists "see rooms" on public.rooms;
create policy "see rooms" on public.rooms for select to anon, authenticated using (is_demo or owner = auth.uid() or public.can_enter_room(id));
drop policy if exists "make room" on public.rooms;
create policy "make room" on public.rooms for insert to authenticated
  with check (owner = auth.uid() and exists (select 1 from public.stones s where s.id = stone_id and s.owner = auth.uid()));
drop policy if exists "delete own room" on public.rooms;
create policy "delete own room" on public.rooms for delete to authenticated using (owner = auth.uid());

drop policy if exists "see members" on public.room_members;
create policy "see members" on public.room_members for select to authenticated using (public.can_enter_room(room_id));
drop policy if exists "leave room" on public.room_members;
create policy "leave room" on public.room_members for delete to authenticated using (uid = auth.uid());

drop policy if exists "read room talk" on public.room_messages;
create policy "read room talk" on public.room_messages for select to anon, authenticated using (public.can_enter_room(room_id));
drop policy if exists "write room talk" on public.room_messages;
create policy "write room talk" on public.room_messages for insert to authenticated with check (owner = auth.uid() and public.can_enter_room(room_id));
drop policy if exists "delete own talk" on public.room_messages;
create policy "delete own talk" on public.room_messages for delete to authenticated using (owner = auth.uid());

grant select on public.rooms, public.room_messages to anon, authenticated;
grant insert, delete on public.rooms to authenticated;
grant select, delete on public.room_members to authenticated;
grant insert, delete on public.room_messages to authenticated;

-- 방을 만들면 만든 사람이 첫 가족, 데모 표시는 못 바꾸게
create or replace function public.room_init() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  new.owner := auth.uid(); new.is_demo := false; new.invite := substr(replace(gen_random_uuid()::text, '-', ''), 1, 20);
  return new;
end $$;
drop trigger if exists room_init on public.rooms;
create trigger room_init before insert on public.rooms for each row execute function public.room_init();
create or replace function public.room_owner_member() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.owner is not null and not new.is_demo then
    insert into public.room_members (room_id, uid) values (new.id, new.owner) on conflict do nothing;
  end if;
  return new;
end $$;
drop trigger if exists room_owner_member on public.rooms;
create trigger room_owner_member after insert on public.rooms for each row execute function public.room_owner_member();

-- 초대 링크로 가족 되기
create or replace function public.join_room(p_invite text, p_name text default '') returns uuid language plpgsql security definer set search_path = public as $$
declare r uuid;
begin
  if auth.uid() is null then raise exception '먼저 마을에 들어와 주세요'; end if;
  select id into r from public.rooms where invite = p_invite;
  if r is null then raise exception '초대 링크가 맞지 않아요'; end if;
  insert into public.room_members (room_id, uid, name) values (r, auth.uid(), left(coalesce(p_name, ''), 12))
    on conflict (room_id, uid) do update set name = case when excluded.name <> '' then excluded.name else public.room_members.name end;
  return r;
end $$;
grant execute on function public.join_room(text, text) to authenticated;

-- 가족 대화는 한 시간에 40개까지
create or replace function public.guard_rate() returns trigger language plpgsql security definer set search_path = public as $$
declare lim int; recent int;
begin
  if auth.uid() is null then return new; end if;
  lim := case tg_table_name when 'candles' then 60 when 'guestbook' then 15 when 'photos' then 10 when 'letters' then 5 when 'room_messages' then 40 else 10 end;
  execute format('select count(*) from public.%I where owner = $1 and created_at > now() - interval ''1 hour''', tg_table_name)
    into recent using auth.uid();
  if recent >= lim then raise exception '잠시 후에 다시 해주세요'; end if;
  new.owner := auth.uid();
  return new;
end $$;
drop trigger if exists guard_rate on public.room_messages;
create trigger guard_rate before insert on public.room_messages for each row execute function public.guard_rate();

-- 데모 방: 콩이네
insert into public.rooms (stone_id, title, is_demo, owner)
select '00000000-0000-0000-0000-000000000001', '콩이네 방', true, '00000000-0000-0000-0000-000000000000'
where not exists (select 1 from public.rooms where stone_id = '00000000-0000-0000-0000-000000000001');

-- 광장의 무지개 아파트 자리도 추모비 금지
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
       or sqrt(power(new.x + 27, 2) + power(new.z - 14, 2)) < 3.3
       or sqrt(power(new.x - 21, 2) + power(new.z + 19, 2)) < 6 then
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
