-- Anonimización del volcado de producción a staging y desarrollo (base de datos global de Quantiverso).
-- Los IDs nunca se cambian: una persona es la misma en todos los entornos y en las apps de staging.
-- Datos personales por tabla:
--   auth.users: email, teléfono, metadatos (nombre, foto de Google), identidades de Google
--   public.perfiles: nombre, apellidos, telefono, foto_url
--   public.borrados_cuenta: ultimo_error (puede contener datos de la app)
begin;

update auth.users set
  email = 'usuario-' || left(id::text, 8) || '@ejemplo.com',
  phone = null,
  encrypted_password = crypt('Estrella2026', gen_salt('bf')),
  raw_user_meta_data = jsonb_build_object('nombre', 'Persona ' || left(id::text, 4)),
  email_confirmed_at = coalesce(email_confirmed_at, now());

update auth.identities set
  identity_data = jsonb_build_object('sub', provider_id, 'email', 'usuario-' || left(user_id::text, 8) || '@ejemplo.com');

-- Factores 2FA reales fuera: en staging cualquiera entra con "Entrar como"
delete from auth.mfa_factors;

update public.perfiles set
  nombre = 'Persona ' || left(id::text, 4),
  apellidos = null,
  telefono = null,
  foto_url = null;

update public.borrados_cuenta set ultimo_error = null;

commit;
