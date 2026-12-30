-- Dec 30 gift: gems sync column + Vishan Anjana test balance.
alter table public.profiles add column if not exists gems integer not null default 0;
update public.profiles set coins = greatest(coins, 10000000), gems = greatest(gems, 1000000), updated_at = now() where lower(display_name) = 'vishan anjana';
select display_name, coins, gems, updated_at from public.profiles where lower(display_name) = 'vishan anjana';
