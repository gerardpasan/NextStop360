-- NextStop360: viajes compartidos en directo y avisos push al llegar.
-- Todas las tablas llevan RLS activado y sin políticas: solo se accede mediante las funciones de abajo.

create table if not exists public.ns360_cfg (k text primary key, v jsonb not null);
alter table public.ns360_cfg enable row level security;

create table if not exists public.ns360_viajes (
  id uuid primary key default gen_random_uuid(),
  secreto_hash text not null,
  nombre text,
  itinerario jsonb not null,
  app_url text,
  estado text not null default 'en_camino' check (estado in ('en_camino','transbordo','llegado','cancelado')),
  lat double precision, lon double precision, prec real,
  eta timestamptz,
  llegada timestamptz,
  creado timestamptz not null default now(),
  actualizado timestamptz not null default now()
);
alter table public.ns360_viajes enable row level security;
create index if not exists ns360_viajes_creado on public.ns360_viajes (creado);

create table if not exists public.ns360_seguidores (
  viaje uuid not null references public.ns360_viajes(id) on delete cascade,
  endpoint text not null,
  p256dh text not null,
  auth text not null,
  creado timestamptz not null default now(),
  enviado timestamptz,
  primary key (viaje, endpoint)
);
alter table public.ns360_seguidores enable row level security;

-- Clave interna para la función de avisos (la usa pg_cron/pg_net, nunca el navegador)
insert into public.ns360_cfg(k, v)
values ('cron', jsonb_build_object('t', encode(extensions.gen_random_bytes(32), 'hex')))
on conflict (k) do nothing;

create or replace function public.ns360_ok(token text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select v->>'t' from public.ns360_cfg where k = 'cron') = token, false)
$$;

-- ===== Funciones para la app (anon) =====

-- Crear un viaje compartido. Devuelve su id (para el enlace) y un secreto (solo para el móvil del viajero).
create or replace function public.ns360_crear(nombre text, itinerario jsonb, eta timestamptz, app_url text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare s text := encode(extensions.gen_random_bytes(24), 'hex'); nid uuid;
begin
  if itinerario is null or jsonb_typeof(itinerario) <> 'object' or length(itinerario::text) > 8000 then
    raise exception 'itinerario no valido';
  end if;
  if app_url is not null and (app_url !~ '^https://[A-Za-z0-9.-]+(/[A-Za-z0-9._~/-]*)?$' or length(app_url) > 200) then
    app_url := null;
  end if;
  insert into public.ns360_viajes(secreto_hash, nombre, itinerario, eta, app_url)
  values (encode(extensions.digest(s, 'sha256'), 'hex'), left(nullif(trim(nombre), ''), 40), itinerario,
          case when eta between now() - interval '1 hour' and now() + interval '12 hours' then eta end, app_url)
  returning id into nid;
  return jsonb_build_object('id', nid, 'secreto', s);
end $$;

-- Actualizar posición y estado (solo con el secreto del viajero). Al llegar, lanza los avisos al momento.
create or replace function public.ns360_actualizar(id uuid, secreto text, lat double precision, lon double precision,
  prec real, estado text, eta timestamptz)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v public.ns360_viajes; tok text;
begin
  select * into v from public.ns360_viajes x where x.id = ns360_actualizar.id;
  if v.id is null or v.secreto_hash <> encode(extensions.digest(coalesce(secreto, ''), 'sha256'), 'hex') then
    raise exception 'no autorizado';
  end if;
  if v.estado in ('llegado', 'cancelado') or v.creado < now() - interval '24 hours' then return false; end if;
  if estado not in ('en_camino', 'transbordo', 'llegado', 'cancelado') then raise exception 'estado no valido'; end if;
  if lat is not null and (lat not between 38.5 and 40.5 or lon not between 1 and 4.5) then lat := null; lon := null; end if;
  update public.ns360_viajes x set
    lat = coalesce(ns360_actualizar.lat, x.lat), lon = coalesce(ns360_actualizar.lon, x.lon),
    prec = case when ns360_actualizar.lat is not null then ns360_actualizar.prec else x.prec end,
    estado = ns360_actualizar.estado,
    eta = case when ns360_actualizar.eta between now() - interval '1 hour' and now() + interval '12 hours' then ns360_actualizar.eta else x.eta end,
    llegada = case when ns360_actualizar.estado = 'llegado' then now() else x.llegada end,
    actualizado = now()
  where x.id = v.id;
  if estado = 'llegado' and exists (select 1 from public.ns360_seguidores s where s.viaje = v.id) then
    select c.v->>'t' into tok from public.ns360_cfg c where c.k = 'cron';
    perform net.http_post(
      url := 'https://tvfcohlmputcscmqyllw.supabase.co/functions/v1/ns360-push',
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-ns360', tok),
      body := '{}'::jsonb, timeout_milliseconds := 4000);
  end if;
  return true;
end $$;

-- Ver un viaje (lo usa quien sigue el enlace). Solo viajes de las últimas 24 horas.
create or replace function public.ns360_ver(id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('nombre', v.nombre, 'itinerario', v.itinerario, 'estado', v.estado,
    'lat', v.lat, 'lon', v.lon, 'prec', v.prec, 'eta', v.eta, 'llegada', v.llegada,
    'actualizado', v.actualizado, 'ahora', now())
  from public.ns360_viajes v
  where v.id = ns360_ver.id and v.creado > now() - interval '24 hours'
$$;

-- Clave pública para suscribirse a los avisos
create or replace function public.ns360_vapid() returns text
language sql stable security definer set search_path = '' as $$
  select v->>'pub' from public.ns360_cfg where k = 'vapid'
$$;

-- Suscribirse a «Avisarme cuando llegue»
create or replace function public.ns360_seguir(id uuid, sub jsonb)
returns boolean language plpgsql security definer set search_path = '' as $$
declare ep text := sub->>'endpoint'; host text;
begin
  if not exists (select 1 from public.ns360_viajes v where v.id = ns360_seguir.id and v.creado > now() - interval '24 hours'
                 and v.estado not in ('cancelado')) then
    raise exception 'viaje no encontrado';
  end if;
  if ep is null or length(ep) > 1000 or ep !~ '^https://[A-Za-z0-9.-]+/' then raise exception 'suscripcion no valida'; end if;
  host := lower(substring(ep from '^https://([A-Za-z0-9.-]+)/'));
  if not (host = 'fcm.googleapis.com' or host = 'updates.push.services.mozilla.com' or host like '%.push.services.mozilla.com'
          or host = 'web.push.apple.com' or host like '%.push.apple.com' or host like '%.notify.windows.com') then
    raise exception 'servicio de avisos no permitido';
  end if;
  if (sub->'keys'->>'p256dh') !~ '^[A-Za-z0-9_-]{80,100}$' or (sub->'keys'->>'auth') !~ '^[A-Za-z0-9_-]{16,30}$' then
    raise exception 'claves no validas';
  end if;
  if (select count(*) from public.ns360_seguidores s where s.viaje = ns360_seguir.id) >= 20 then raise exception 'demasiados seguidores'; end if;
  insert into public.ns360_seguidores(viaje, endpoint, p256dh, auth)
  values (ns360_seguir.id, ep, sub->'keys'->>'p256dh', sub->'keys'->>'auth')
  on conflict (viaje, endpoint) do update set p256dh = excluded.p256dh, auth = excluded.auth;
  return true;
end $$;

-- ===== Funciones para la función de avisos (service_role) =====

create or replace function public.ns360_clave(token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not public.ns360_ok(token) then raise exception 'no autorizado'; end if;
  return (select v from public.ns360_cfg where k = 'vapid');
end $$;

create or replace function public.ns360_clave_set(token text, v jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not public.ns360_ok(token) then raise exception 'no autorizado'; end if;
  insert into public.ns360_cfg(k, v) values ('vapid', v) on conflict (k) do nothing;
  return (select c.v from public.ns360_cfg c where c.k = 'vapid');
end $$;

-- Avisos pendientes: seguidores de viajes que han llegado y aún no han recibido el aviso
create or replace function public.ns360_trabajo(token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare out jsonb;
begin
  if not public.ns360_ok(token) then raise exception 'no autorizado'; end if;
  with pend as (
    update public.ns360_seguidores s set enviado = now()
    from public.ns360_viajes v
    where s.viaje = v.id and s.enviado is null and v.estado = 'llegado' and v.llegada > now() - interval '6 hours'
    returning s.endpoint, s.p256dh, s.auth, v.id, v.nombre, v.itinerario, v.llegada, v.app_url
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'endpoint', endpoint, 'p256dh', p256dh, 'auth', auth,
    'title', coalesce(nombre, 'Tu contacto') || ' ha llegado',
    'body', 'Ha llegado a ' || coalesce(left(itinerario->>'d', 80), 'su destino') || ' a las '
            || to_char(llegada at time zone 'Europe/Madrid', 'HH24:MI') || '.',
    'url', coalesce(app_url, '') || '?v=' || id, 'tag', 'ns360-' || id)), '[]'::jsonb)
  into out from pend;
  return out;
end $$;

create or replace function public.ns360_caducadas(token text, endpoints text[]) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.ns360_ok(token) then raise exception 'no autorizado'; end if;
  delete from public.ns360_seguidores where endpoint = any(endpoints);
end $$;

-- Limpieza: nada se guarda más de 24 horas
create or replace function public.ns360_limpiar() returns void
language sql security definer set search_path = '' as $$
  delete from public.ns360_viajes where creado < now() - interval '24 hours';
$$;

-- Permisos: la app solo puede usar estas cinco funciones
revoke all on table public.ns360_cfg, public.ns360_viajes, public.ns360_seguidores from anon, authenticated;
revoke execute on function public.ns360_ok(text), public.ns360_clave(text), public.ns360_clave_set(text, jsonb),
  public.ns360_trabajo(text), public.ns360_caducadas(text, text[]), public.ns360_limpiar(),
  public.ns360_crear(text, jsonb, timestamptz, text), public.ns360_actualizar(uuid, text, double precision, double precision, real, text, timestamptz),
  public.ns360_ver(uuid), public.ns360_vapid(), public.ns360_seguir(uuid, jsonb)
  from public, anon, authenticated;
grant execute on function public.ns360_crear(text, jsonb, timestamptz, text), public.ns360_actualizar(uuid, text, double precision, double precision, real, text, timestamptz),
  public.ns360_ver(uuid), public.ns360_vapid(), public.ns360_seguir(uuid, jsonb) to anon, authenticated;
grant execute on function public.ns360_clave(text), public.ns360_clave_set(text, jsonb), public.ns360_trabajo(text),
  public.ns360_caducadas(text, text[]), public.ns360_limpiar() to service_role;

-- Tarea programada: cada 5 minutos limpia lo antiguo y reintenta avisos pendientes
select cron.schedule('ns360-cada-5-min', '*/5 * * * *', $cron$
  select public.ns360_limpiar();
  select net.http_post(
    url := 'https://tvfcohlmputcscmqyllw.supabase.co/functions/v1/ns360-push',
    headers := jsonb_build_object('Content-Type','application/json','x-ns360',(select v->>'t' from public.ns360_cfg where k='cron')),
    body := '{}'::jsonb, timeout_milliseconds := 4000)
  where exists (select 1 from public.ns360_seguidores s join public.ns360_viajes v on v.id = s.viaje
                where s.enviado is null and v.estado = 'llegado');
$cron$);
