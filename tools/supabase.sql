-- 憨包戰紀：帳號的雲端存檔。在 Supabase 的 SQL Editor 整段貼上跑一次就好（重跑也不會壞）。
-- 另外要到 Authentication → Sign In / Providers → Email，把「Confirm email」關掉
-- （遊戲的帳號是「名字@players.hanbao-saga.app」這種假信箱，收不到驗證信）。

-- 每個帳號一列：整份遊戲進度放在 data，rev 是版本（每存一次加一，用來發現「別台裝置存過了」）。
create table if not exists public.saves (
  user_id uuid primary key references auth.users (id) on delete cascade,
  name text not null default '',
  data json not null default '{}'::json,   -- 用 json 不用 jsonb：jsonb 會重排欄位的順序，讀回來跟這台裝置存的就不一樣了
  rev integer not null default 0,
  updated_at timestamptz not null default now(),
  constraint saves_data_size check (octet_length(data::text) < 1000000),
  constraint saves_name_size check (char_length(name) <= 32)
);

create or replace function public.saves_touch() returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists saves_touch on public.saves;
create trigger saves_touch before update on public.saves
for each row execute function public.saves_touch();

-- 權限：一定要開 RLS。登入的人只能讀、新增、修改自己那一列；沒登入的人什麼都碰不到。
alter table public.saves enable row level security;

drop policy if exists "saves: read own" on public.saves;
create policy "saves: read own" on public.saves
for select to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "saves: insert own" on public.saves;
create policy "saves: insert own" on public.saves
for insert to authenticated with check ((select auth.uid()) = user_id);

drop policy if exists "saves: update own" on public.saves;
create policy "saves: update own" on public.saves
for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

revoke all on public.saves from anon;
grant select, insert, update on public.saves to authenticated;

-- 刪掉自己的帳號（雲端存檔跟著一起刪）。只刪得到呼叫的人自己。
create or replace function public.delete_account() returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

revoke all on function public.delete_account() from public, anon;
grant execute on function public.delete_account() to authenticated;

-- ---- 玩家忘記密碼的時候（沒有信箱可以寄重設信）：在 SQL Editor 跑下面這一行，把帳號名稱（小寫）和新密碼換掉。
-- update auth.users set encrypted_password = extensions.crypt('新密碼', extensions.gen_salt('bf'))
--   where email = '帳號名稱@players.hanbao-saga.app';
