-- Spin & Win Money Gift: schema + secure RPCs
create extension if not exists pgcrypto;

create table if not exists public.gift_games (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  title text not null default 'Spin & Win!',
  admin_token_hash text not null,
  created_at timestamptz not null default now()
);
create table if not exists public.gift_prizes (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.gift_games(id) on delete cascade,
  amount integer not null check (amount > 0),
  remaining integer not null check (remaining >= 0),
  original_quantity integer not null default 0 check (original_quantity >= 0)
);
create table if not exists public.gift_claims (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.gift_games(id) on delete cascade,
  prize_id uuid references public.gift_prizes(id) on delete set null,
  amount integer not null,
  player_name text not null default 'Guest',
  claimed_at timestamptz not null default now()
);

alter table public.gift_games enable row level security;
alter table public.gift_prizes enable row level security;
alter table public.gift_claims enable row level security;
revoke all on public.gift_games, public.gift_prizes, public.gift_claims from anon, authenticated;

create or replace function public.get_gift_game(p_slug text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'title', g.title,
    'prizes', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'amount', p.amount, 'remaining', p.remaining) order by p.amount) from gift_prizes p where p.game_id = g.id and p.remaining > 0), '[]'::jsonb),
    'spins_left', coalesce((select sum(p.remaining) from gift_prizes p where p.game_id = g.id), 0),
    'total_remaining', coalesce((select sum(p.amount * p.remaining) from gift_prizes p where p.game_id = g.id), 0)
  ) from gift_games g where g.slug = p_slug;
$$;

create or replace function public.claim_gift_prize(p_slug text, p_player_name text default 'Guest')
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_game gift_games%rowtype; v_prize gift_prizes%rowtype;
begin
  select * into v_game from gift_games where slug = p_slug for update;
  if not found then raise exception 'Game not found'; end if;
  select * into v_prize from gift_prizes where game_id = v_game.id and remaining > 0 order by random() limit 1 for update;
  if not found then raise exception 'All prizes have been claimed'; end if;
  update gift_prizes set remaining = remaining - 1 where id = v_prize.id;
  insert into gift_claims(game_id, prize_id, amount, player_name) values (v_game.id, v_prize.id, v_prize.amount, left(coalesce(nullif(trim(p_player_name), ''), 'Guest'), 50));
  return jsonb_build_object('amount', v_prize.amount);
end;
$$;

create or replace function public.admin_update_gift_game(p_slug text, p_admin_token text, p_title text, p_prizes jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare v_game gift_games%rowtype; v_item jsonb;
begin
  select * into v_game from gift_games where slug = p_slug for update;
  if not found or crypt(p_admin_token, v_game.admin_token_hash) <> v_game.admin_token_hash then raise exception 'Invalid admin password'; end if;
  if jsonb_typeof(p_prizes) <> 'array' then raise exception 'Invalid prize list'; end if;
  update gift_games set title = left(coalesce(nullif(trim(p_title), ''), 'Spin & Win!'), 80) where id = v_game.id;
  delete from gift_prizes where game_id = v_game.id;
  for v_item in select * from jsonb_array_elements(p_prizes) loop
    if (v_item->>'amount')::integer <= 0 or (v_item->>'quantity')::integer < 0 then raise exception 'Prize amount must be positive and quantity cannot be negative'; end if;
    if (v_item->>'quantity')::integer > 0 then
      insert into gift_prizes(game_id, amount, remaining, original_quantity) values (v_game.id, (v_item->>'amount')::integer, (v_item->>'quantity')::integer, (v_item->>'quantity')::integer);
    end if;
  end loop;
end;
$$;

create or replace function public.admin_reset_gift_game(p_slug text, p_admin_token text)
returns void language plpgsql security definer set search_path = public as $$
declare v_game gift_games%rowtype;
begin
  select * into v_game from gift_games where slug = p_slug for update;
  if not found or crypt(p_admin_token, v_game.admin_token_hash) <> v_game.admin_token_hash then raise exception 'Invalid admin password'; end if;
  update gift_prizes set remaining = original_quantity where game_id = v_game.id;
  delete from gift_claims where game_id = v_game.id;
end;
$$;

revoke all on function public.get_gift_game(text) from public;
revoke all on function public.claim_gift_prize(text,text) from public;
revoke all on function public.admin_update_gift_game(text,text,text,jsonb) from public;
revoke all on function public.admin_reset_gift_game(text,text) from public;
grant execute on function public.get_gift_game(text) to anon, authenticated;
grant execute on function public.claim_gift_prize(text,text) to anon, authenticated;
grant execute on function public.admin_update_gift_game(text,text,text,jsonb) to anon, authenticated;
grant execute on function public.admin_reset_gift_game(text,text) to anon, authenticated;

-- Create the initial game. Change the admin password below before running this script.
-- Default admin password: CHANGE-ME-TO-A-LONG-RANDOM-PASSWORD
insert into public.gift_games(slug, title, admin_token_hash)
values ('birthday-gift', 'Spin & Win!', crypt('CHANGE-ME-TO-A-LONG-RANDOM-PASSWORD', gen_salt('bf')))
on conflict (slug) do nothing;
insert into public.gift_prizes(game_id, amount, remaining, original_quantity)
select g.id, v.amount, v.quantity, v.quantity
from public.gift_games g
cross join (values (20,2),(50,2),(100,1),(200,1),(500,1)) as v(amount, quantity)
where g.slug = 'birthday-gift'
  and not exists (select 1 from public.gift_prizes p where p.game_id = g.id);

-- Enable Realtime for prize changes (safe to run if already added).
alter publication supabase_realtime add table public.gift_prizes;
