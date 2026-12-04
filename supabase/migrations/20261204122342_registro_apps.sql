-- Base de datos global de Quantiverso (la madre). Parte 2: registro de apps (fuente única),
-- catálogo de partículas y métricas públicas. Vive en el mismo proyecto que la Cuenta Quantiverso.
-- Lectura pública (anon) para el universo, la tabla periódica, el buscador y el listado.
-- Escritura solo con service_role o rol admin (panel de administración, fase posterior).

create extension if not exists unaccent with schema extensions;
create extension if not exists pg_trgm with schema extensions;

-- Cada partícula ocupa la casilla de un elemento real de la tabla periódica, con su símbolo y número
-- (decidido por Moli, 2026-12-03). Las casillas sin partícula se muestran deshabilitadas.
create table public.particulas (
  simbolo text primary key check (simbolo ~ '^[A-Z][a-z]?$'),
  numero_atomico smallint not null unique check (numero_atomico between 1 and 118),
  nombre text not null unique,
  significado text not null,
  color text not null unique check (color ~ '^#[0-9a-fA-F]{6}$'),
  creada_en timestamptz not null default now()
);

create table public.sistemas_solares (
  slug text primary key check (slug ~ '^[a-z0-9-]+$'),
  nombre text not null unique,
  categoria text not null,
  dominio text unique,                    -- p. ej. artenia.com (decisión de Desarrollo)
  color text not null check (color ~ '^#[0-9a-fA-F]{6}$')
);

create type public.estado_app as enum ('borrador', 'publicada', 'retirada');
create table public.apps (
  slug text primary key check (slug ~ '^[a-z0-9-]+$'),
  nombre text not null unique,
  descripcion text not null check (char_length(descripcion) <= 280),
  sistema_solar text not null references public.sistemas_solares (slug),
  particula_principal text not null references public.particulas (simbolo),
  color_primario text not null check (color_primario ~ '^#[0-9a-fA-F]{6}$'),
  url text not null check (url ~ '^https://'),
  oauth_client_id text unique,            -- su client_id en la Cuenta Quantiverso de este entorno
  endpoint_borrado text check (endpoint_borrado ~ '^https://'),
  estado public.estado_app not null default 'borrador',
  version text,
  version_fecha date,
  alta_en date not null default current_date
);

-- Las 5 partículas de valores de cada app
create table public.app_valores (
  app_slug text not null references public.apps (slug) on delete cascade,
  particula text not null references public.particulas (simbolo),
  orden smallint not null check (orden between 1 and 5),
  primary key (app_slug, particula),
  unique (app_slug, orden)
);

-- Métricas públicas, ya redondeadas (las exactas viven en el almacén de análisis)
create table public.metricas_publicas (
  app_slug text primary key references public.apps (slug) on delete cascade,
  usuarios_mes_tramo text,                -- '1.000 a 5.000'; null = app nueva
  usuarios_mes_orden int,                 -- límite inferior del tramo, para ordenar y para el tamaño del planeta
  tendencia_pct numeric(5,1),             -- crecimiento de usuarios activos semanales en 4 semanas
  estabilidad_pct numeric(4,1),           -- sesiones sin errores + disponibilidad del último mes
  calculado_en timestamptz not null default now()
);

-- Búsqueda tolerante a tildes y errores
create function public.sin_tildes(t text) returns text language sql immutable parallel safe
  set search_path = '' as $$ select lower(extensions.unaccent('extensions.unaccent'::regdictionary, t)) $$;
create index apps_busqueda_trgm on public.apps using gin (public.sin_tildes(nombre || ' ' || descripcion) extensions.gin_trgm_ops);

create view public.apps_publicas with (security_invoker = true) as
  select a.slug, a.nombre, a.descripcion, a.sistema_solar, s.nombre as sistema_nombre, s.categoria,
         a.particula_principal, a.color_primario, a.url, a.version, a.version_fecha, a.alta_en,
         array(select v.particula from public.app_valores v where v.app_slug = a.slug order by v.orden) as valores,
         m.usuarios_mes_tramo, m.usuarios_mes_orden, m.tendencia_pct, m.estabilidad_pct
  from public.apps a
  join public.sistemas_solares s on s.slug = a.sistema_solar
  left join public.metricas_publicas m on m.app_slug = a.slug
  where a.estado = 'publicada';

-- Una app publicada tiene exactamente 5 valores
create function public.comprobar_valores() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.estado = 'publicada' and (select count(*) from public.app_valores where app_slug = new.slug) <> 5 then
    raise exception 'La app % necesita 5 partículas de valores para publicarse', new.slug;
  end if;
  return new;
end $$;
create trigger apps_valores_al_publicar before insert or update of estado on public.apps
  for each row execute function public.comprobar_valores();

-- RLS: lectura pública de lo publicado; sin escritura para anon ni authenticated
alter table public.particulas enable row level security;
alter table public.sistemas_solares enable row level security;
alter table public.apps enable row level security;
alter table public.app_valores enable row level security;
alter table public.metricas_publicas enable row level security;

create policy "lectura pública" on public.particulas for select to anon, authenticated using (true);
create policy "lectura pública" on public.sistemas_solares for select to anon, authenticated using (true);
create policy "lectura pública de publicadas" on public.apps for select to anon, authenticated using (estado = 'publicada');
create policy "lectura pública de publicadas" on public.app_valores for select to anon, authenticated
  using (exists (select 1 from public.apps a where a.slug = app_slug and a.estado = 'publicada'));
create policy "lectura pública de publicadas" on public.metricas_publicas for select to anon, authenticated
  using (exists (select 1 from public.apps a where a.slug = app_slug and a.estado = 'publicada'));
-- oauth_client_id y endpoint_borrado no son públicos: se quita el permiso de tabla y se dan solo
-- las columnas públicas (un revoke por columna no basta si queda el permiso de tabla).
revoke select on public.apps from anon, authenticated;
grant select (slug, nombre, descripcion, sistema_solar, particula_principal, color_primario, url,
              estado, version, version_fecha, alta_en) on public.apps to anon, authenticated;
