-- NextStop360 · Recordatorios de temporada (opcionales, apagados por defecto). Solo se guarda el móvil mientras están encendidos.
create table if not exists public.ns360_temp_subs(
  endpoint text primary key, p256dh text not null, auth text not null,
  creado timestamptz not null default now(), usado timestamptz not null default now());
create table if not exists public.ns360_temporada(
  id text primary key check (id ~ '^[a-z0-9_-]{2,40}$'),
  dia text not null check (dia ~ '^(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$'),
  titulo text not null check (length(titulo) between 1 and 60),
  cuerpo text not null check (length(cuerpo) between 1 and 200),
  url text not null default './' check (url ~ '^\./[A-Za-z0-9?=&_-]{0,60}$'),
  activo boolean not null default true);
create table if not exists public.ns360_temporada_env(
  endpoint text not null, id text not null, anio int not null, enviado timestamptz not null default now(),
  primary key(endpoint,id,anio));
create index if not exists ns360_temporada_env_ep on public.ns360_temporada_env(endpoint, enviado);
alter table public.ns360_temp_subs enable row level security;
alter table public.ns360_temporada enable row level security;
alter table public.ns360_temporada_env enable row level security;
revoke all on public.ns360_temp_subs, public.ns360_temporada, public.ns360_temporada_env from anon, authenticated;

insert into public.ns360_temporada(id,dia,titulo,cuerpo) values
('santsebastia-1','01-10','🔥 Sant Sebastià se acerca','Revetla, conciertos y foguerons: este año ve en bus y olvídate de aparcar.'),
('santsebastia-2','01-18','🎶 Mañana es la Revetla','Mira cómo volver en transporte público y pon la alarma de parada.'),
('tierra-1','04-12','🌍 Este mes, deja el coche un día','Prueba a ir al trabajo o a clase en bus, metro o tren y mira cuánto tardas.'),
('tierra-2','04-21','🌱 Mañana es el Día de la Tierra','Un viaje en transporte público también cuenta.'),
('bici-1','05-27','🚲 Llega el buen tiempo','Prueba BiciPalma sola o combinada con bus o metro.'),
('bici-2','06-03','🚲 Hoy es el Día Mundial de la Bicicleta','Busca tu ruta con BiciPalma: en Palma la app te enseña las bicis libres.'),
('playa-1','06-20','🏖️ A la playa sin buscar aparcamiento','Busca tu ruta en bus TIB o EMT y llega sin agobios.'),
('playa-2','06-23','🌙 Nit de Sant Joan','Si vas a la playa esta noche, mira cómo volver en transporte público.'),
('curso-1','09-08','🎒 Vuelta a la rutina','Guarda tu destino de cada día y pruébalo en bus, metro o tren.'),
('curso-2','09-16','🌿 Empieza la Semana Europea de la Movilidad','El día 22 es el Día sin coche. ¿Te apuntas a moverte en transporte público?'),
('navidad-1','11-28','✨ Luces de Navidad en Palma','Ve al centro en bus o metro y olvídate del aparcamiento.'),
('navidad-2','12-12','🎄 Compras de Navidad sin coche','Mira tu ruta y pon la alarma para no pasarte de parada.')
on conflict (id) do nothing;

-- Encender (guarda el móvil y marca que se ha usado) o apagar (lo borra)
create or replace function public.ns360_temp(sub jsonb, on_ boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.ns360_sub_ok(sub) then raise exception 'suscripcion no valida'; end if;
  if coalesce(on_, false) then
    if not exists (select 1 from public.ns360_temp_subs t where t.endpoint = sub->>'endpoint')
       and (select count(*) from public.ns360_temp_subs) >= 50000 then raise exception 'servidor lleno'; end if;
    insert into public.ns360_temp_subs(endpoint,p256dh,auth) values (sub->>'endpoint', sub->'keys'->>'p256dh', sub->'keys'->>'auth')
    on conflict (endpoint) do update set p256dh = excluded.p256dh, auth = excluded.auth, usado = now();
  else
    delete from public.ns360_temp_subs t where t.endpoint = sub->>'endpoint';
    delete from public.ns360_temporada_env e where e.endpoint = sub->>'endpoint';
  end if;
  return true;
end $$;
revoke all on function public.ns360_temp(jsonb, boolean) from public;
grant execute on function public.ns360_temp(jsonb, boolean) to anon, authenticated;

-- Quién toca hoy (lo usan el envío y la tarea programada)
create or replace function public.ns360_temp_pendientes()
returns table(endpoint text, p256dh text, auth text, id text, titulo text, cuerpo text, url text)
language sql stable security definer set search_path = '' as $$
  select s.endpoint, s.p256dh, s.auth, t.id, t.titulo, t.cuerpo, t.url
  from public.ns360_temporada t cross join public.ns360_temp_subs s
  where extract(hour from now() at time zone 'Europe/Madrid') = 11
    and t.activo and t.dia = to_char(now() at time zone 'Europe/Madrid','MM-DD')
    and s.usado < now() - interval '3 days'
    and not exists (select 1 from public.ns360_temporada_env x where x.endpoint = s.endpoint and x.enviado > now() - interval '6 days')
  limit 500
$$;
revoke all on function public.ns360_temp_pendientes() from public, anon, authenticated;

do $do$
declare f text := pg_get_functiondef('public.ns360_trabajo(text)'::regprocedure);
  viejo text := E'  return a || b || c || d;\nend $function$';
  nuevo text := $a$
  -- 5) Recordatorios de temporada (solo quien los ha encendido; a las 11 de Madrid; no a quien ha usado la app en 3 días; separados 6 días)
  with p as (select * from public.ns360_temp_pendientes()),
  ins as (
    insert into public.ns360_temporada_env(endpoint,id,anio)
    select p.endpoint, p.id, extract(year from now() at time zone 'Europe/Madrid')::int from p
    on conflict do nothing returning endpoint, id)
  select coalesce(jsonb_agg(jsonb_build_object('endpoint', p.endpoint, 'p256dh', p.p256dh, 'auth', p.auth,
    'title', p.titulo, 'body', p.cuerpo, 'url', p.url, 'tag', 'ns360-temp', 'tipo', 'temporada')), '[]'::jsonb)
  into e from ins join p on p.endpoint = ins.endpoint and p.id = ins.id;
  return a || b || c || d || e;
end $function$$a$;
begin
  if position('ns360_temp_pendientes' in f) > 0 then return; end if;
  if (length(f) - length(replace(f, viejo, ''))) / length(viejo) <> 1 then raise exception 'no encuentro el final de ns360_trabajo'; end if;
  f := replace(f, viejo, nuevo);
  f := replace(f, 'declare a jsonb; b jsonb; c jsonb; d jsonb;', 'declare a jsonb; b jsonb; c jsonb; d jsonb; e jsonb;');
  execute f;
end $do$;

-- Tarea: cada 5 minutos entre las 10 y las 12 UTC; solo llama al envío a las 11 de Madrid y si hay a quién avisar. Limpieza diaria.
select cron.schedule('ns360-temporada', '*/5 9-10 * * *',
  $c$select public.ns360_lanzar() where exists (select 1 from public.ns360_temp_pendientes());$c$);
select cron.schedule('ns360-temporada-limpieza', '23 4 * * *',
  $c$delete from public.ns360_temporada_env where enviado < now() - interval '400 days'; delete from public.ns360_temp_subs where usado < now() - interval '400 days';$c$);
