-- Primo invisible: pega todo esto en Supabase > SQL Editor y pulsa Run.
-- Antes, cambia 'CAMBIA-ESTE-PIN' (última línea de la sección 1) por tu PIN de organizador.

-- 1. Tablas ------------------------------------------------------------
create table if not exists public.primos (
  id      uuid primary key default gen_random_uuid(),
  nombre  text not null check (char_length(nombre) between 1 and 40),
  deseos  jsonb not null default '[]',
  codigo  text not null unique,
  creado  timestamptz not null default now()
);
create table if not exists public.sorteo (
  da     uuid primary key references public.primos(id) on delete cascade,
  recibe uuid not null references public.primos(id) on delete cascade
);
create table if not exists public.ajustes (clave text primary key, valor text not null);
insert into public.ajustes values ('admin_pin', 'CAMBIA-ESTE-PIN')
  on conflict (clave) do update set valor = excluded.valor;

-- Nadie lee las tablas directamente: todo pasa por las funciones de abajo.
alter table public.primos  enable row level security;
alter table public.sorteo  enable row level security;
alter table public.ajustes enable row level security;
revoke all on public.primos, public.sorteo, public.ajustes from anon, authenticated;

-- 2. Funciones internas --------------------------------------------------
create or replace function public._codigo() returns text
language plpgsql set search_path = public as $$
declare a text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; c text;
begin
  loop
    c := '';
    for i in 1..6 loop c := c || substr(a, 1 + floor(random() * length(a))::int, 1); end loop;
    exit when not exists (select 1 from primos where codigo = c);
  end loop;
  return c;
end $$;

create or replace function public._deseos(d jsonb) returns jsonb
language sql immutable as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           't', left(trim(e->>'t'), 90),
           'l', left(coalesce(trim(e->>'l'), ''), 300)) order by o), '[]'::jsonb)
  from (select e, o from jsonb_array_elements(case when jsonb_typeof(d) = 'array' then d else '[]'::jsonb end)
          with ordinality x(e, o)
        where coalesce(trim(e->>'t'), '') <> '' order by o limit 4) s
$$;

create or replace function public._admin(p_pin text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from ajustes where clave = 'admin_pin' and valor = p_pin) then
    raise exception 'PIN incorrecto';
  end if;
end $$;

-- 3. Funciones públicas ----------------------------------------------------
create or replace function public.apuntarse(p_nombre text, p_deseos jsonb) returns json
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_c text;
begin
  if coalesce(trim(p_nombre), '') = '' then raise exception 'Falta el nombre'; end if;
  if exists (select 1 from primos where lower(nombre) = lower(trim(p_nombre))) then
    raise exception 'Ya hay alguien apuntado con ese nombre. Si eres tú, entra con tu código.';
  end if;
  v_c := _codigo();
  insert into primos (nombre, deseos, codigo)
    values (left(trim(p_nombre), 40), _deseos(p_deseos), v_c) returning id into v_id;
  return json_build_object('id', v_id, 'codigo', v_c);
end $$;

create or replace function public.actualizar(p_codigo text, p_nombre text, p_deseos jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(trim(p_nombre), '') = '' then raise exception 'Falta el nombre'; end if;
  update primos set nombre = left(trim(p_nombre), 40), deseos = _deseos(p_deseos)
   where codigo = upper(trim(p_codigo));
  if not found then raise exception 'Código no válido'; end if;
end $$;

create or replace function public.mi_ficha(p_codigo text) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'nombre', p.nombre, 'deseos', p.deseos,
    'sorteo', exists (select 1 from sorteo),
    'primo', (select json_build_object('nombre', r.nombre, 'deseos', r.deseos)
                from sorteo s join primos r on r.id = s.recibe where s.da = p.id))
  from primos p where p.codigo = upper(trim(p_codigo))
$$;

create or replace function public.lista_primos()
returns table (nombre text, n int, en_sorteo boolean)
language sql stable security definer set search_path = public as $$
  select p.nombre, jsonb_array_length(p.deseos), exists (select 1 from sorteo s where s.da = p.id)
  from primos p order by lower(p.nombre)
$$;

create function public.admin_lista(p_pin text)
returns table (id uuid, nombre text, n int, en_sorteo boolean)
language plpgsql security definer set search_path = public as $$
begin
  perform _admin(p_pin);
  return query select p.id, p.nombre, jsonb_array_length(p.deseos),
                      exists (select 1 from sorteo s where s.da = p.id)
               from primos p order by lower(p.nombre);
end $$;

-- Si alguien pierde su código, el organizador le genera uno nuevo
create or replace function public.nuevo_codigo(p_pin text, p_id uuid) returns text
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  perform _admin(p_pin);
  c := _codigo();
  update primos set codigo = c where id = p_id;
  if not found then raise exception 'Ese primo ya no existe'; end if;
  return c;
end $$;

create or replace function public.hacer_sorteo(p_pin text) returns int
language plpgsql security definer set search_path = public as $$
declare ids uuid[]; n int;
begin
  perform _admin(p_pin);
  select array_agg(id order by random()) into ids from primos;
  n := coalesce(array_length(ids, 1), 0);
  if n < 3 then raise exception 'Hacen falta al menos 3 primos'; end if;
  delete from sorteo where true;
  -- Una sola cadena aleatoria: nadie se toca a sí mismo.
  for i in 1..n loop insert into sorteo values (ids[i], ids[(i % n) + 1]); end loop;
  return n;
end $$;

create or replace function public.borrar_sorteo(p_pin text) returns void
language plpgsql security definer set search_path = public as $$
begin perform _admin(p_pin); delete from sorteo where true; end $$;

create or replace function public.borrar_primo(p_pin text, p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin perform _admin(p_pin); delete from primos where id = p_id; end $$;

-- Cada primo puede borrarse a sí mismo con su código
create or replace function public.borrarme(p_codigo text) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from primos where codigo = upper(trim(p_codigo));
  if not found then raise exception 'Código no válido'; end if;
end $$;
grant execute on function public.borrarme(text) to anon;

-- 4. Permisos ------------------------------------------------------------
revoke execute on function public._codigo(), public._deseos(jsonb), public._admin(text) from public, anon, authenticated;
grant execute on function
  public.apuntarse(text, jsonb), public.actualizar(text, text, jsonb), public.mi_ficha(text),
  public.lista_primos(), public.admin_lista(text), public.hacer_sorteo(text),
  public.borrar_sorteo(text), public.borrar_primo(text, uuid), public.nuevo_codigo(text, uuid)
to anon;
