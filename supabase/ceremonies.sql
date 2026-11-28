-- 온라인 추모식: 날짜와 시간을 정해 두면 그 시간에 가족·친구가 추모비 앞에 함께 모여요
create table if not exists public.ceremonies (
  id uuid primary key default gen_random_uuid(),
  stone_id uuid not null references public.stones(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 30),
  host_name text not null default '' check (char_length(host_name) <= 12),
  starts_at timestamptz not null,
  hidden boolean not null default false,
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists ceremonies_time_idx on public.ceremonies (starts_at) where not hidden;
create index if not exists ceremonies_stone_idx on public.ceremonies (stone_id);
alter table public.ceremonies enable row level security;
drop policy if exists "read ceremonies" on public.ceremonies;
create policy "read ceremonies" on public.ceremonies for select to anon, authenticated using (not hidden);
drop policy if exists "add ceremony" on public.ceremonies;
create policy "add ceremony" on public.ceremonies for insert to authenticated with check (owner = auth.uid());
drop policy if exists "delete own ceremony" on public.ceremonies;
create policy "delete own ceremony" on public.ceremonies for delete to authenticated using (owner = auth.uid());
drop policy if exists "admin read ceremonies" on public.ceremonies;
create policy "admin read ceremonies" on public.ceremonies for select to authenticated using (public.is_admin());
drop policy if exists "admin update ceremonies" on public.ceremonies;
create policy "admin update ceremonies" on public.ceremonies for update to authenticated using (public.is_admin()) with check (public.is_admin());
grant select on public.ceremonies to anon, authenticated;
grant insert, delete on public.ceremonies to authenticated;
grant update (hidden) on public.ceremonies to authenticated;

-- 시간은 지금부터 1년 안, 한 사람이 한 시간에 3개까지
create or replace function public.guard_ceremony() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if new.starts_at < now() - interval '10 minutes' then raise exception '이미 지난 시간이에요'; end if;
  if new.starts_at > now() + interval '366 days' then raise exception '1년 안의 날짜로 정해주세요'; end if;
  if (select count(*) from public.ceremonies where owner = auth.uid() and created_at > now() - interval '1 hour') >= 3 then
    raise exception '잠시 후에 다시 해주세요';
  end if;
  new.owner := auth.uid(); new.hidden := false;
  return new;
end $$;
drop trigger if exists guard_ceremony on public.ceremonies;
create trigger guard_ceremony before insert on public.ceremonies for each row execute function public.guard_ceremony();
