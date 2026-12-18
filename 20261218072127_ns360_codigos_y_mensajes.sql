-- NextStop360 v0.9: enlaces cortos, chat entre viajero y seguidores, avisos de mensajes.

alter table public.ns360_viajes
  add column if not exists codigo text unique,
  add column if not exists v_endpoint text,
  add column if not exists v_p256dh text,
  add column if not exists v_auth text;

create table if not exists public.ns360_mensajes (
  id bigserial primary key,
  viaje uuid not null references public.ns360_viajes(id) on delete cascade,
  de text not null check (de in ('viajero', 'seguidor')),
  quien text,
  texto text not null,
  creado timestamptz not null default now(),
  push timestamptz
);
alter table public.ns360_mensajes enable row level security;
create index if not exists ns360_mensajes_viaje on public.ns360_mensajes (viaje, id);
revoke all on table public.ns360_mensajes from anon, authenticated;

-- Código corto para el enlace (8 caracteres sin letras que se confundan)
create or replace function public.ns360_codigo() returns text
language plpgsql security definer set search_path = '' as $$
declare a text := 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea; c text;
begin
  loop
    b := extensions.gen_random_bytes(8); c := '';
    for i in 0..7 loop c := c || substr(a, (get_byte(b, i) % length(a)) + 1, 1); end loop;
    exit when not exists (select 1 from public.ns360_viajes where codigo = c);
  end loop;
  return c;
end $$;

-- Lanza la función de avisos al momento
create or replace function public.ns360_lanzar() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(
    url := 'https://tvfcohlmputcscmqyllw.supabase.co/functions/v1/ns360-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-ns360', (select v->>'t' from public.ns360_cfg where k = 'cron')),
    body := '{}'::jsonb, timeout_milliseconds := 4000);
end $$;

-- Crear viaje: ahora devuelve también el código corto
create or replace function public.ns360_crear(nombre text, itinerario jsonb, eta timestamptz, app_url text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare s text := encode(extensions.gen_random_bytes(24), 'hex'); nid uuid; c text := public.ns360_codigo();
begin
  if itinerario is null or jsonb_typeof(itinerario) <> 'object' or length(itinerario::text) > 8000 then
    raise exception 'itinerario no valido';
  end if;
  if app_url is not null and (app_url !~ '^https://[A-Za-z0-9.-]+(/[A-Za-z0-9._~/-]*)?$' or length(app_url) > 200) then
    app_url := null;
  end if;
  insert into public.ns360_viajes(secreto_hash, nombre, itinerario, eta, app_url, codigo)
  values (encode(extensions.digest(s, 'sha256'), 'hex'), left(nullif(trim(nombre), ''), 40), itinerario,
          case when eta between now() - interval '1 hour' and now() + interval '12 hours' then eta end, app_url, c)
  returning id into nid;
  return jsonb_build_object('id', nid, 'secreto', s, 'codigo', c);
end $$;

-- Ver un viaje por código corto (o id), con los últimos mensajes
create or replace function public.ns360_ver_c(c text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('codigo', v.codigo, 'nombre', v.nombre, 'itinerario', v.itinerario, 'estado', v.estado,
    'lat', v.lat, 'lon', v.lon, 'prec', v.prec, 'eta', v.eta, 'llegada', v.llegada, 'creado', v.creado,
    'actualizado', v.actualizado, 'ahora', now(),
    'mensajes', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'de', m.de, 'quien', m.quien, 'texto', m.texto, 't', m.creado) order by m.id)
                 from (select * from public.ns360_mensajes x where x.viaje = v.id order by x.id desc limit 60) m), '[]'::jsonb))
  from public.ns360_viajes v
  where (v.codigo = ns360_ver_c.c or v.id::text = ns360_ver_c.c) and v.creado > now() - interval '24 hours'
$$;

-- Comprueba una suscripción push (mismas reglas que ns360_seguir)
create or replace function public.ns360_sub_ok(sub jsonb) returns boolean
language plpgsql immutable set search_path = '' as $$
declare ep text := sub->>'endpoint'; host text;
begin
  if ep is null or length(ep) > 1000 or ep !~ '^https://[A-Za-z0-9.-]+/' then return false; end if;
  host := lower(substring(ep from '^https://([A-Za-z0-9.-]+)/'));
  if not (host = 'fcm.googleapis.com' or host = 'updates.push.services.mozilla.com' or host like '%.push.services.mozilla.com'
          or host = 'web.push.apple.com' or host like '%.push.apple.com' or host like '%.notify.windows.com') then return false; end if;
  return (sub->'keys'->>'p256dh') ~ '^[A-Za-z0-9_-]{80,100}$' and (sub->'keys'->>'auth') ~ '^[A-Za-z0-9_-]{16,30}$';
end $$;

-- Seguir (avisos al llegar y de mensajes) por código corto
create or replace function public.ns360_seguir_c(c text, sub jsonb)
returns boolean language plpgsql security definer set search_path = '' as $$
declare vid uuid;
begin
  select id into vid from public.ns360_viajes v where (v.codigo = c or v.id::text = c) and v.creado > now() - interval '24 hours';
  if vid is null then raise exception 'viaje no encontrado'; end if;
  return public.ns360_seguir(vid, sub);
end $$;

-- El viajero activa los avisos de mensajes en su móvil
create or replace function public.ns360_viajero_push(id uuid, secreto text, sub jsonb)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.ns360_viajes v where v.id = ns360_viajero_push.id
                 and v.secreto_hash = encode(extensions.digest(coalesce(secreto, ''), 'sha256'), 'hex')) then
    raise exception 'no autorizado';
  end if;
  if not public.ns360_sub_ok(sub) then raise exception 'suscripcion no valida'; end if;
  update public.ns360_viajes v set v_endpoint = sub->>'endpoint', v_p256dh = sub->'keys'->>'p256dh', v_auth = sub->'keys'->>'auth'
  where v.id = ns360_viajero_push.id;
  return true;
end $$;

-- Mensaje de un seguidor al viajero
create or replace function public.ns360_msg(c text, quien text, texto text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v public.ns360_viajes;
begin
  select * into v from public.ns360_viajes x where (x.codigo = c or x.id::text = c) and x.creado > now() - interval '24 hours';
  if v.id is null then raise exception 'viaje no encontrado'; end if;
  texto := left(trim(coalesce(texto, '')), 300);
  if texto = '' then raise exception 'mensaje vacio'; end if;
  if (select count(*) from public.ns360_mensajes m where m.viaje = v.id) >= 300 then raise exception 'demasiados mensajes'; end if;
  if (select count(*) from public.ns360_mensajes m where m.viaje = v.id and m.creado > now() - interval '1 minute') >= 15 then
    raise exception 'espera un momento';
  end if;
  insert into public.ns360_mensajes(viaje, de, quien, texto) values (v.id, 'seguidor', left(nullif(trim(quien), ''), 40), texto);
  if v.v_endpoint is not null then perform public.ns360_lanzar(); end if;
  return true;
end $$;

-- Mensaje del viajero a sus seguidores
create or replace function public.ns360_msg_v(id uuid, secreto text, texto text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v public.ns360_viajes;
begin
  select * into v from public.ns360_viajes x where x.id = ns360_msg_v.id;
  if v.id is null or v.secreto_hash <> encode(extensions.digest(coalesce(secreto, ''), 'sha256'), 'hex') then raise exception 'no autorizado'; end if;
  texto := left(trim(coalesce(texto, '')), 300);
  if texto = '' then raise exception 'mensaje vacio'; end if;
  if (select count(*) from public.ns360_mensajes m where m.viaje = v.id) >= 300 then raise exception 'demasiados mensajes'; end if;
  insert into public.ns360_mensajes(viaje, de, quien, texto) values (v.id, 'viajero', v.nombre, texto);
  if exists (select 1 from public.ns360_seguidores s where s.viaje = v.id) then perform public.ns360_lanzar(); end if;
  return true;
end $$;

-- Al llegar: usar la función común para lanzar avisos
create or replace function public.ns360_actualizar(id uuid, secreto text, lat double precision, lon double precision,
  prec real, estado text, eta timestamptz)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v public.ns360_viajes;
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
  if estado = 'llegado' and exists (select 1 from public.ns360_seguidores s where s.viaje = v.id) then perform public.ns360_lanzar(); end if;
  return true;
end $$;

-- Avisos pendientes: llegadas y mensajes
create or replace function public.ns360_trabajo(token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a jsonb; b jsonb;
begin
  if not public.ns360_ok(token) then raise exception 'no autorizado'; end if;
  -- 1) Llegadas
  with pend as (
    update public.ns360_seguidores s set enviado = now()
    from public.ns360_viajes v
    where s.viaje = v.id and s.enviado is null and v.estado = 'llegado' and v.llegada > now() - interval '6 hours'
    returning s.endpoint, s.p256dh, s.auth, v.id, v.codigo, v.nombre, v.itinerario, v.llegada, v.app_url
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'endpoint', endpoint, 'p256dh', p256dh, 'auth', auth,
    'title', coalesce(nombre, 'Tu contacto') || ' ha llegado',
    'body', 'Ha llegado a ' || coalesce(left(itinerario->>'d', 80), 'su destino') || ' a las '
            || to_char(llegada at time zone 'Europe/Madrid', 'HH24:MI') || '.',
    'url', coalesce(app_url, '') || '?v=' || coalesce(codigo, id::text), 'tag', 'ns360-' || id)), '[]'::jsonb)
  into a from pend;
  -- 2) Mensajes nuevos (de la última hora)
  with nuevos as (
    update public.ns360_mensajes m set push = now()
    where m.push is null and m.creado > now() - interval '1 hour'
    returning m.viaje, m.de, m.quien, m.texto, m.id
  ), destinos as (
    select n.id mid, v.v_endpoint endpoint, v.v_p256dh p256dh, v.v_auth auth,
           'Mensaje de ' || coalesce(n.quien, 'tu contacto') title, n.texto body,
           coalesce(v.app_url, '') || '?mi=1' url, 'ns360-msg-' || v.id tag
    from nuevos n join public.ns360_viajes v on v.id = n.viaje
    where n.de = 'seguidor' and v.v_endpoint is not null
    union all
    select n.id, s.endpoint, s.p256dh, s.auth,
           coalesce(v.nombre, 'Tu contacto') || ' te escribe', n.texto,
           coalesce(v.app_url, '') || '?v=' || coalesce(v.codigo, v.id::text), 'ns360-msg-' || v.id
    from nuevos n join public.ns360_viajes v on v.id = n.viaje join public.ns360_seguidores s on s.viaje = v.id
    where n.de = 'viajero'
  )
  select coalesce(jsonb_agg(jsonb_build_object('endpoint', endpoint, 'p256dh', p256dh, 'auth', auth,
    'title', title, 'body', left(body, 200), 'url', url, 'tag', tag)), '[]'::jsonb)
  into b from destinos;
  return a || b;
end $$;

create or replace function public.ns360_caducadas(token text, endpoints text[]) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.ns360_ok(token) then raise exception 'no autorizado'; end if;
  delete from public.ns360_seguidores where endpoint = any(endpoints);
  update public.ns360_viajes set v_endpoint = null, v_p256dh = null, v_auth = null where v_endpoint = any(endpoints);
end $$;

-- Permisos
revoke execute on function public.ns360_codigo(), public.ns360_lanzar(), public.ns360_sub_ok(jsonb),
  public.ns360_ver_c(text), public.ns360_seguir_c(text, jsonb), public.ns360_viajero_push(uuid, text, jsonb),
  public.ns360_msg(text, text, text), public.ns360_msg_v(uuid, text, text)
  from public, anon, authenticated;
grant execute on function public.ns360_ver_c(text), public.ns360_seguir_c(text, jsonb), public.ns360_viajero_push(uuid, text, jsonb),
  public.ns360_msg(text, text, text), public.ns360_msg_v(uuid, text, text) to anon, authenticated;
-- ns360_crear y ns360_actualizar se han reemplazado: se asegura que la app pueda seguir usándolas
grant execute on function public.ns360_crear(text, jsonb, timestamptz, text),
  public.ns360_actualizar(uuid, text, double precision, double precision, real, text, timestamptz) to anon, authenticated;

-- La tarea cada 5 minutos también reintenta los mensajes pendientes
select cron.unschedule('ns360-cada-5-min');
select cron.schedule('ns360-cada-5-min', '*/5 * * * *', $cron$
  select public.ns360_limpiar();
  select public.ns360_lanzar()
  where exists (select 1 from public.ns360_seguidores s join public.ns360_viajes v on v.id = s.viaje
                where s.enviado is null and v.estado = 'llegado')
     or exists (select 1 from public.ns360_mensajes m where m.push is null and m.creado > now() - interval '1 hour');
$cron$);
