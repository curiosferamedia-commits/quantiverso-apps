-- Perfil ampliado (Moli, 2026-12-04): apellidos y teléfono, y si la persona ya hizo la configuración inicial.
-- Población del universo: número real de cuentas, legible sin sesión (solo el número).
alter table public.perfiles
  add column apellidos text check (apellidos is null or char_length(apellidos) <= 120),
  add column telefono text check (telefono is null or telefono ~ '^\+?[0-9 ]{6,20}$'),
  add column configurado_en timestamptz;

create or replace function public.crear_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  insert into public.perfiles (id, nombre, apellidos, foto_url)
  values (
    new.id,
    left(coalesce(nullif(m ->> 'nombre', ''), nullif(m ->> 'given_name', ''), nullif(m ->> 'full_name', ''),
                  nullif(m ->> 'name', ''), split_part(new.email, '@', 1)), 80),
    left(coalesce(nullif(m ->> 'apellidos', ''), nullif(m ->> 'family_name', '')), 120),
    nullif(m ->> 'avatar_url', '')
  );
  return new;
end $$;
revoke execute on function public.crear_perfil() from public, anon, authenticated;

create function public.poblacion() returns bigint
language sql stable security definer set search_path = '' as $$ select count(*) from auth.users $$;
revoke execute on function public.poblacion() from public;
grant execute on function public.poblacion() to anon, authenticated;
