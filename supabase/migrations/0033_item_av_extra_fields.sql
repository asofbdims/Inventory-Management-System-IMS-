alter table public.items add column if not exists "isWireCable" boolean not null default false;
alter table public.items add column if not exists "cableLength" text not null default '';
alter table public.items add column if not exists "connectivity" text not null default '';
