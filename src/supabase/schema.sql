-- TiStock Pro — schéma initial multi-boutiques
-- Exécuter dans Supabase SQL Editor. Toutes les tables métier sont protégées par RLS.
create extension if not exists pgcrypto;

create table if not exists public.shops (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null unique references auth.users(id) on delete cascade,
 name text not null default 'Ma boutique',
 slug text not null unique,
 whatsapp_phone text,
 created_at timestamptz not null default now()
);

create table if not exists public.products (
 id uuid primary key default gen_random_uuid(),
 shop_id uuid not null references public.shops(id) on delete cascade,
 name text not null,
 description text,
 price numeric(12,2) not null check(price >= 0),
 stock integer not null default 0 check(stock >= 0),
 image_url text,
 created_at timestamptz not null default now()
);

create table if not exists public.orders (
 id uuid primary key default gen_random_uuid(),
 shop_id uuid not null references public.shops(id) on delete cascade,
 product_id uuid references public.products(id) on delete set null,
 product_name text not null,
 customer_name text not null,
 customer_phone text,
 quantity integer not null check(quantity > 0),
 total numeric(12,2) not null check(total >= 0),
 status text not null default 'pending' check(status in ('pending','paid','delivered')),
 stock_deducted boolean not null default false,
 created_at timestamptz not null default now()
);

alter table public.shops enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;

-- Chaque commerçant ne peut gérer que sa boutique et ses données.
create policy "owner manages own shop" on public.shops for all
 using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy "owner manages own products" on public.products for all
 using (exists(select 1 from public.shops s where s.id=shop_id and s.owner_id=auth.uid()))
 with check (exists(select 1 from public.shops s where s.id=shop_id and s.owner_id=auth.uid()));

create policy "owner reads own orders" on public.orders for select
 using (exists(select 1 from public.shops s where s.id=shop_id and s.owner_id=auth.uid()));
-- Lecture publique des vitrines et produits disponibles. Les clients ne peuvent pas modifier les stocks.
create policy "public reads available products" on public.products for select using (stock > 0);

-- Le catalogue public ne révèle jamais owner_id ni les autres champs internes de la boutique.
create or replace function public.get_public_shop(p_slug text)
returns table(id uuid, name text, slug text, whatsapp_phone text)
language sql stable security definer set search_path=public
as $$
 select s.id,s.name,s.slug,s.whatsapp_phone
 from public.shops s where s.slug=p_slug limit 1;
$$;
revoke all on function public.get_public_shop(text) from public;
grant execute on function public.get_public_shop(text) to anon, authenticated;

-- Création de commande publique : le serveur vérifie le produit, le stock et calcule le total.
create or replace function public.create_public_order(
 p_shop_id uuid, p_product_id uuid, p_customer_name text,
 p_customer_phone text, p_quantity integer
) returns uuid language plpgsql security definer set search_path=public
as $$
declare p public.products%rowtype; new_id uuid;
begin
 if length(trim(coalesce(p_customer_name,''))) < 2 then raise exception 'Veuillez saisir votre nom'; end if;
 if p_quantity is null or p_quantity < 1 or p_quantity > 25 then raise exception 'Quantité invalide'; end if;
 select * into p from public.products
 where id=p_product_id and shop_id=p_shop_id and stock > 0;
 if not found then raise exception 'Produit indisponible'; end if;
 if p.stock < p_quantity then raise exception 'Stock insuffisant'; end if;
 insert into public.orders(shop_id,product_id,product_name,customer_name,customer_phone,quantity,total,status)
 values(p_shop_id,p.id,p.name,trim(p_customer_name),nullif(trim(coalesce(p_customer_phone,'')),''),p_quantity,p.price*p_quantity,'pending')
 returning id into new_id;
 return new_id;
end; $$;
revoke all on function public.create_public_order(uuid,uuid,text,text,integer) from public;
grant execute on function public.create_public_order(uuid,uuid,text,text,integer) to anon, authenticated;

-- Le statut et la déduction du stock sont modifiés dans une transaction côté serveur.
create or replace function public.update_order_status(p_order_id uuid, p_new_status text)
returns void language plpgsql security definer set search_path=public
as $$
declare
 o public.orders%rowtype;
 s_owner uuid;
 p_stock integer;
begin
 if p_new_status not in ('pending','paid','delivered') then raise exception 'Statut invalide'; end if;
 select * into o from public.orders where id=p_order_id for update;
 if not found then raise exception 'Commande introuvable'; end if;
 select owner_id into s_owner from public.shops where id=o.shop_id;
 if s_owner is distinct from auth.uid() then raise exception 'Accès refusé'; end if;
 if o.status = p_new_status then return; end if;
 if o.status <> 'pending' and p_new_status = 'pending' then raise exception 'Un paiement confirmé ne peut pas être annulé ici'; end if;
 if o.status='pending' and p_new_status in ('paid','delivered') and not o.stock_deducted then
   if o.product_id is null then raise exception 'Produit introuvable'; end if;
   select stock into p_stock from public.products where id=o.product_id for update;
   if p_stock < o.quantity then raise exception 'Stock insuffisant'; end if;
   update public.products set stock=stock-o.quantity where id=o.product_id;
   update public.orders set stock_deducted=true where id=p_order_id;
 end if;
 update public.orders set status=p_new_status where id=p_order_id;
end; $$;
revoke all on function public.update_order_status(uuid,text) from public;
grant execute on function public.update_order_status(uuid,text) to authenticated;

-- Créer automatiquement une boutique lors de l'inscription.
create or replace function public.create_shop_for_new_user()
returns trigger language plpgsql security definer set search_path=public
as $$
declare base_slug text;
begin
 base_slug := trim(both '-' from regexp_replace(lower(unaccent(coalesce(new.raw_user_meta_data->>'shop_name','ma-boutique'))),'[^a-z0-9]+','-','g'));
 if base_slug='' then base_slug:='boutique'; end if;
 insert into public.shops(owner_id,name,slug)
 values(new.id,coalesce(nullif(new.raw_user_meta_data->>'shop_name',''),'Ma boutique'),base_slug||'-'||substr(new.id::text,1,6))
 on conflict(owner_id) do nothing;
 return new;
end; $$;
-- unaccent est optionnel; activer l’extension avant le trigger.
create extension if not exists unaccent;
drop trigger if exists on_auth_user_created_shop on auth.users;
create trigger on_auth_user_created_shop after insert on auth.users
 for each row execute procedure public.create_shop_for_new_user();
