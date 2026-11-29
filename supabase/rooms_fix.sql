-- 초대 코드 만들기를 기본 함수로 (pgcrypto 없이)
alter table public.rooms alter column invite set default substr(replace(gen_random_uuid()::text, '-', ''), 1, 20);
create or replace function public.room_init() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  new.owner := auth.uid(); new.is_demo := false; new.invite := substr(replace(gen_random_uuid()::text, '-', ''), 1, 20);
  return new;
end $$;
-- 점검 중 남은 시험용 추모비 정리
delete from public.stones where name in ('방점검', '방점검2') and zone = 2;

-- 방을 만든 그 순간에도 만든 사람이 바로 볼 수 있게
drop policy if exists "see rooms" on public.rooms;
create policy "see rooms" on public.rooms for select to anon, authenticated using (is_demo or owner = auth.uid() or public.can_enter_room(id));
