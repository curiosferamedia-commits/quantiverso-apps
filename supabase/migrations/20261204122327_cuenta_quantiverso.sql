-- Base de datos global de Quantiverso (la madre): proyecto Supabase quantiverso-{dev,staging,prod}, región UE.
-- Parte 1: Cuenta Quantiverso. Identity Provider del ecosistema: Supabase Auth con el OAuth 2.1 Server activado.
-- auth.users (email, contraseña, Google, 2FA) lo gestiona Supabase; aquí solo va lo propio de Quantiverso.
-- Requisitos fuera de SQL (panel o config.toml):
--   [auth.oauth_server] enabled = true; ruta de autorización = /oauth/consent (la sirve la app Quantiverso)
--   claves de firma asimétricas (RS256/ES256): los ID tokens fallan con HS256
--   comprobación de contraseñas filtradas activada; MFA TOTP activado

create extension if not exists citext with schema extensions;

-- Perfil público mínimo de cada persona
create table public.perfiles (
  id uuid primary key references auth.users (id) on delete cascade,
  nombre text not null check (char_length(nombre) between 1 and 80),
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

-- Roles globales del ecosistema; viajan en el token (custom access token hook)
create type public.rol_global as enum ('desarrollador', 'admin_quantiverso');
create table public.roles_globales (
  usuario_id uuid not null references auth.users (id) on delete cascade,
  rol public.rol_global not null,
  asignado_en timestamptz not null default now(),
  primary key (usuario_id, rol)
);

-- Consentimientos por app cliente. Supabase guarda la autorización OAuth, pero no ofrece
-- una lista para el usuario, así que la pantalla "Apps conectadas" lee de aquí.
-- client_id = el de la app registrada en Authentication > OAuth Apps.
create table public.consentimientos (
  usuario_id uuid not null references auth.users (id) on delete cascade,
  client_id text not null,
  app_slug text not null,                 -- id de la app en el registro de la app Quantiverso
  comparte_nombre boolean not null default true,
  comparte_email boolean not null default true,
  concedido_en timestamptz not null default now(),
  retirado_en timestamptz,
  primary key (usuario_id, client_id)
);
create index consentimientos_activos on public.consentimientos (usuario_id) where retirado_en is null;

-- Borrado de cuenta en cascada: una fila por app conectada, para mostrar el estado y reintentar
create type public.estado_borrado as enum ('pendiente', 'borrando', 'borrado', 'error');
create table public.borrados_cuenta (
  id bigint generated always as identity primary key,
  usuario_id uuid not null,               -- sin FK: la fila sobrevive al borrado de auth.users
  client_id text not null,
  app_slug text not null,
  estado public.estado_borrado not null default 'pendiente',
  intentos int not null default 0,
  ultimo_error text,
  solicitado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  unique (usuario_id, client_id)
);

-- RLS en todas las tablas
alter table public.perfiles enable row level security;
alter table public.roles_globales enable row level security;
alter table public.consentimientos enable row level security;
alter table public.borrados_cuenta enable row level security;

create policy "perfil propio: leer" on public.perfiles for select using (auth.uid() = id);
create policy "perfil propio: editar" on public.perfiles for update using (auth.uid() = id) with check (auth.uid() = id);
create policy "perfil propio: crear" on public.perfiles for insert with check (auth.uid() = id);

create policy "roles propios: leer" on public.roles_globales for select using (auth.uid() = usuario_id);
-- escribir roles: solo service_role (sin política para authenticated)

create policy "consentimientos propios: leer" on public.consentimientos for select using (auth.uid() = usuario_id);
create policy "consentimientos propios: conceder" on public.consentimientos for insert with check (auth.uid() = usuario_id);
create policy "consentimientos propios: retirar" on public.consentimientos for update using (auth.uid() = usuario_id) with check (auth.uid() = usuario_id);

create policy "borrados propios: leer" on public.borrados_cuenta for select using (auth.uid() = usuario_id);
-- crear y avanzar borrados: función de borde con service_role (llama al endpoint de borrado de cada app)

-- Al registrarse, crear el perfil con el nombre del alta
create function public.crear_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.perfiles (id, nombre)
  values (new.id, coalesce(nullif(new.raw_user_meta_data ->> 'nombre', ''), split_part(new.email, '@', 1)));
  return new;
end $$;
create trigger al_crear_usuario after insert on auth.users
  for each row execute function public.crear_perfil();

create function public.tocar_actualizado() returns trigger language plpgsql set search_path = '' as $$
begin new.actualizado_en = now(); return new; end $$;
create trigger perfiles_actualizado before update on public.perfiles for each row execute function public.tocar_actualizado();
create trigger borrados_actualizado before update on public.borrados_cuenta for each row execute function public.tocar_actualizado();
