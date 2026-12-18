-- NextStop360 v1.1: alarmas de respaldo enviadas desde el servidor (llegan con la pantalla apagada)
-- y aviso a los padres si el viaje no ha llegado a su hora y el móvil no envía la posición.

alter table public.ns360_viajes
  add column if not exists pre_at timestamptz,
  add column if not exists lleg_at timestamptz,
  add column if not exists parada text,
  add column if not exists parada_pre text,
  add column if not exists transbordo boolean not null default false,
  add column if not exists pre_env boolean not null default false,
  add column if not exists lleg_env boolean not null default false,
  add column if not exists retraso_env boolean not null default false;

-- El viajero indica cuándo debe sonar el primer aviso y la alarma de llegada (según el horario)
create or replace function public.ns360_programar(id uuid, secreto text, pre_at timestamptz, lleg_at timestamptz,
  parada text, parada_pre text, transbordo boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v public.ns360_viajes;
begin
  select * into v from public.ns360_viajes x where x.id = ns360_programar.id;
  if v.id is null or v.secreto_hash <> encode(extensions.digest(coalesce(secreto, ''), 'sha256'), 'hex') then
    raise exception 'no autorizado';
  end if;
  if v.estado in ('llegado', 'cancelado') then return false; end if;
  if pre_at is not null and pre_at not between now() - interval '10 minutes' and now() + interval '6 hours' then pre_at := null; end if;
  if lleg_at is not null and lleg_at not between now() - interval '10 minutes' and now() + interval '6 hours' then lleg_at := null; end if;
  update public.ns360_viajes x set
    pre_at = ns360_programar.pre_at,
    lleg_at = ns360_programar.lleg_at,
    parada = left(ns360_programar.parada, 80),
    parada_pre = left(ns360_programar.parada_pre, 80),
    transbordo = coalesce(ns360_programar.transbordo, false),
    -- una hora nueva en el futuro vuelve a armar el aviso; si ya pasó, no se repite
    pre_env = case when ns360_programar.pre_at > now() + interval '20 seconds' then false else x.pre_env end,
    lleg_env = case when ns360_programar.lleg_at > now() + interval '20 seconds' then false else x.lleg_env end
  where x.id = v.id;
  return true;
end $$;

-- Al llegar o cancelar, se desarman las alarmas del servidor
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
    pre_at = case when ns360_actualizar.estado in ('llegado', 'cancelado') then null else x.pre_at end,
    lleg_at = case when ns360_actualizar.estado in ('llegado', 'cancelado') then null else x.lleg_at end,
    retraso_env = case when ns360_actualizar.lat is not null then false else x.retraso_env end,
    actualizado = now()
  where x.id = v.id;
  if estado = 'llegado' and exists (select 1 from public.ns360_seguidores s where s.viaje = v.id) then perform public.ns360_lanzar(); end if;
  return true;
end $$;

-- Avisos pendientes: llegadas, mensajes, alarmas del viajero y retrasos para los padres
create or replace function public.ns360_trabajo(token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a jsonb; b jsonb; c jsonb; d jsonb;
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
    select v.v_endpoint endpoint, v.v_p256dh p256dh, v.v_auth auth,
           'Mensaje de ' || coalesce(n.quien, 'tu contacto') title, n.texto body,
           coalesce(v.app_url, '') || '?mi=1' url, 'ns360-msg-' || v.id tag
    from nuevos n join public.ns360_viajes v on v.id = n.viaje
    where n.de = 'seguidor' and v.v_endpoint is not null
    union all
    select s.endpoint, s.p256dh, s.auth,
           coalesce(v.nombre, 'Tu contacto') || ' te escribe', n.texto,
           coalesce(v.app_url, '') || '?v=' || coalesce(v.codigo, v.id::text), 'ns360-msg-' || v.id
    from nuevos n join public.ns360_viajes v on v.id = n.viaje join public.ns360_seguidores s on s.viaje = v.id
    where n.de = 'viajero'
  )
  select coalesce(jsonb_agg(jsonb_build_object('endpoint', endpoint, 'p256dh', p256dh, 'auth', auth,
    'title', title, 'body', left(body, 200), 'url', url, 'tag', tag)), '[]'::jsonb)
  into b from destinos;
  -- 3) Alarmas del viajero (primer aviso y llegada), según el horario
  with pre as (
    update public.ns360_viajes v set pre_env = true
    where v.v_endpoint is not null and v.estado in ('en_camino', 'transbordo') and not v.pre_env
      and v.pre_at is not null and v.pre_at <= now() and v.pre_at > now() - interval '10 minutes'
    returning v.*
  ), lleg as (
    update public.ns360_viajes v set lleg_env = true, pre_env = true
    where v.v_endpoint is not null and v.estado in ('en_camino', 'transbordo') and not v.lleg_env
      and v.lleg_at is not null and v.lleg_at <= now() and v.lleg_at > now() - interval '10 minutes'
    returning v.*
  )
  select coalesce(jsonb_agg(x), '[]'::jsonb) into c from (
    select jsonb_build_object('endpoint', v_endpoint, 'p256dh', v_p256dh, 'auth', v_auth,
      'title', 'Prepárate para bajar',
      'body', 'Según el horario, tu próxima parada es ' || coalesce(parada, 'la tuya') || '. Abre NextStop360.',
      'url', coalesce(app_url, '') || '?mi=1', 'tag', 'ns360-al-' || id, 'tipo', 'alarma') x
    from pre where id not in (select id from lleg)
    union all
    select jsonb_build_object('endpoint', v_endpoint, 'p256dh', v_p256dh, 'auth', v_auth,
      'title', case when transbordo then '¡Bájate! Transbordo' else '¡Bájate ya!' end,
      'body', 'Según el horario estás llegando a ' || coalesce(parada, 'tu parada') || '.',
      'url', coalesce(app_url, '') || '?mi=1', 'tag', 'ns360-al-' || id, 'tipo', 'alarma')
    from lleg
  ) q;
  -- 4) Padres: no ha llegado a su hora y su móvil no envía la posición
  with tarde as (
    update public.ns360_viajes v set retraso_env = true
    where v.estado in ('en_camino', 'transbordo') and not v.retraso_env
      and v.eta is not null and v.eta < now() - interval '5 minutes' and v.actualizado < now() - interval '3 minutes'
      and v.creado > now() - interval '12 hours'
      and exists (select 1 from public.ns360_seguidores s where s.viaje = v.id)
    returning v.*
  )
  select coalesce(jsonb_agg(jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth,
    'title', coalesce(t.nombre, 'Tu contacto') || ' aún no ha llegado',
    'body', 'Debía llegar a ' || coalesce(left(t.itinerario->>'d', 60), 'su destino') || ' sobre las '
            || to_char(t.eta at time zone 'Europe/Madrid', 'HH24:MI') || ' y su móvil no envía la posición desde las '
            || to_char(t.actualizado at time zone 'Europe/Madrid', 'HH24:MI') || '. Puedes escribirle desde la app.',
    'url', coalesce(t.app_url, '') || '?v=' || coalesce(t.codigo, t.id::text), 'tag', 'ns360-tarde-' || t.id)), '[]'::jsonb)
  into d from tarde t join public.ns360_seguidores s on s.viaje = t.id;
  return a || b || c || d;
end $$;

revoke execute on function public.ns360_programar(uuid, text, timestamptz, timestamptz, text, text, boolean) from public, anon, authenticated;
grant execute on function public.ns360_programar(uuid, text, timestamptz, timestamptz, text, text, boolean) to anon, authenticated;
grant execute on function public.ns360_actualizar(uuid, text, double precision, double precision, real, text, timestamptz) to anon, authenticated;

-- Revisión cada minuto (las alarmas necesitan precisión); solo llama a la función si hay algo que enviar
select cron.unschedule('ns360-cada-5-min');
select cron.schedule('ns360-cada-minuto', '* * * * *', $cron$
  select public.ns360_limpiar() where extract(minute from now())::int % 15 = 0;
  select public.ns360_lanzar()
  where exists (select 1 from public.ns360_seguidores s join public.ns360_viajes v on v.id = s.viaje
                where s.enviado is null and v.estado = 'llegado')
     or exists (select 1 from public.ns360_mensajes m where m.push is null and m.creado > now() - interval '1 hour')
     or exists (select 1 from public.ns360_viajes v where v.v_endpoint is not null and v.estado in ('en_camino','transbordo')
                and ((not v.pre_env and v.pre_at <= now() and v.pre_at > now() - interval '10 minutes')
                  or (not v.lleg_env and v.lleg_at <= now() and v.lleg_at > now() - interval '10 minutes')))
     or exists (select 1 from public.ns360_viajes v where v.estado in ('en_camino','transbordo') and not v.retraso_env
                and v.eta < now() - interval '5 minutes' and v.actualizado < now() - interval '3 minutes'
                and v.creado > now() - interval '12 hours'
                and exists (select 1 from public.ns360_seguidores s where s.viaje = v.id));
$cron$);
