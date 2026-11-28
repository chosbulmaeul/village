-- 촛불 마을 관리 기능: 신고 자동 숨김 + 관리자 권한
-- 관리자 = 아래 admins 표에 있는 이메일로 로그인(이메일 링크)한 사람

create table if not exists public.admins (email text primary key);
insert into public.admins (email) values ('chosbulmaeul@gmail.com') on conflict do nothing;
alter table public.admins enable row level security;   -- 정책 없음 = 아무도 직접 못 읽음

create or replace function public.is_admin() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) = false
     and exists (select 1 from public.admins a where a.email = lower(auth.jwt() ->> 'email'));
$$;
grant execute on function public.is_admin() to anon, authenticated;

-- 같은 대상에 서로 다른 3명이 신고하면 자동으로 숨겨요 (관리자가 없을 때도 마을을 지키도록)
create or replace function public.auto_hide() returns trigger language plpgsql security definer set search_path = public as $$
declare n int;
begin
  select count(distinct owner) into n from public.reports where target_table = new.target_table and target_id = new.target_id;
  if n >= 3 then
    execute format('update public.%I set hidden = true where id = $1', new.target_table) using new.target_id;
  end if;
  return new;
end $$;
drop trigger if exists auto_hide on public.reports;
create trigger auto_hide after insert on public.reports for each row execute function public.auto_hide();

-- 한 사람이 같은 대상을 여러 번 신고해도 한 번으로
create unique index if not exists reports_once on public.reports (target_table, target_id, owner);

-- 관리자: 숨긴 것까지 모두 보기, 숨기기/되살리기, 신고 정리, 촛불 정리
drop policy if exists "admin read stones" on public.stones;
create policy "admin read stones" on public.stones for select to authenticated using (public.is_admin());
drop policy if exists "admin update stones" on public.stones;
create policy "admin update stones" on public.stones for update to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "admin delete stones" on public.stones;
create policy "admin delete stones" on public.stones for delete to authenticated using (public.is_admin());

drop policy if exists "admin read guestbook" on public.guestbook;
create policy "admin read guestbook" on public.guestbook for select to authenticated using (public.is_admin());
drop policy if exists "admin update guestbook" on public.guestbook;
create policy "admin update guestbook" on public.guestbook for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "admin read photos" on public.photos;
create policy "admin read photos" on public.photos for select to authenticated using (public.is_admin());
drop policy if exists "admin update photos" on public.photos;
create policy "admin update photos" on public.photos for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "admin read reports" on public.reports;
create policy "admin read reports" on public.reports for select to authenticated using (public.is_admin());
drop policy if exists "admin delete reports" on public.reports;
create policy "admin delete reports" on public.reports for delete to authenticated using (public.is_admin());

drop policy if exists "admin delete candles" on public.candles;
create policy "admin delete candles" on public.candles for delete to authenticated using (public.is_admin());

grant update (hidden) on public.stones, public.guestbook, public.photos to authenticated;
grant select, delete on public.reports to authenticated;
grant delete on public.candles to authenticated;
