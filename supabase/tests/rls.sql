-- Pruebas de RLS y del alta de apps. Se ejecutan tras las migraciones; fallan con excepción.
\set ON_ERROR_STOP on
-- Dos personas: Ana (admin) entra con Google, Leo con email
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'ana@ejemplo.com', '{"full_name":"Ana García","avatar_url":"https://lh3.googleusercontent.com/a/x"}'),
  ('00000000-0000-0000-0000-00000000000b', 'leo@ejemplo.com', '{"given_name":"Leo","family_name":"Pardo Ruiz"}');
insert into public.roles_globales values ('00000000-0000-0000-0000-00000000000a', 'admin_quantiverso');

do $$ begin
  assert (select nombre from public.perfiles where id = '00000000-0000-0000-0000-00000000000a') = 'Ana García', 'perfil Google: nombre';
  assert (select foto_url from public.perfiles where id = '00000000-0000-0000-0000-00000000000a') like 'https://%', 'perfil Google: foto';
  assert (select nombre from public.perfiles where id = '00000000-0000-0000-0000-00000000000b') = 'Leo', 'perfil: nombre de pila';
  assert (select apellidos from public.perfiles where id = '00000000-0000-0000-0000-00000000000b') = 'Pardo Ruiz', 'perfil: apellidos';
  assert (select count(*) from public.particulas) = 12, 'catálogo de partículas';
end $$;

-- El universo empieza vacío
set role anon;
do $$ begin
  assert (select count(*) from public.apps_publicas) = 0, 'universo vacío';
  assert public.poblacion() = 2, 'población = cuentas reales';
end $$;
reset role;

-- Leo (no admin) no puede dar de alta nada ni ver el perfil de Ana
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
set request.jwt.claim.role = 'authenticated';
do $$ begin
  assert (select count(*) from public.perfiles) = 1, 'Leo solo ve su perfil';
  update public.perfiles set telefono = '+34 600 000 000', apellidos = 'Pardo' where id = '00000000-0000-0000-0000-00000000000b';
  update public.perfiles set nombre = 'Pirata' where id = '00000000-0000-0000-0000-00000000000a';
  begin
    insert into public.sistemas_solares values ('pirata', 'Pirata', 'x', null, '#000000');
    raise exception 'Leo pudo crear un sistema';
  exception when insufficient_privilege then null; end;
  begin
    perform public.registrar_app('x','X','x','pirata','Ti',array['Ti','Au','Cl','Pr','S'],'#000000','https://x.com');
    raise exception 'Leo pudo registrar una app';
  exception when raise_exception then
    if sqlerrm like 'Leo%' then raise; end if;
  end;
end $$;

-- Ana (admin) da de alta el primer sistema y la primera app y la publica
reset role;
do $$ begin
  assert (select telefono from public.perfiles where id = '00000000-0000-0000-0000-00000000000b') = '+34 600 000 000', 'Leo edita su teléfono';
  assert (select nombre from public.perfiles where id = '00000000-0000-0000-0000-00000000000a') = 'Ana García', 'Leo no edita a Ana';
end $$;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into public.sistemas_solares values ('artenia', 'Artenia', 'Creatividad', null, '#e4572e');
select public.registrar_app('branding', '[Br]anding', 'Crea la marca de tu proyecto a partir de una idea.',
  'artenia', 'Br', array['Br','Cr','Au','Cl','Ds'], '#e4572e', 'https://branding-curiosfera.onrender.com',
  null, null, '4.0.0');
update public.apps set estado = 'publicada' where slug = 'branding';
reset role;

set role anon;
do $$ begin
  assert (select count(*) from public.apps_publicas) = 1, 'la app publicada se ve';
  assert (select valores from public.apps_publicas where slug = 'branding') = array['Br','Cr','Au','Cl','Ds'], 'valores en orden';
  begin
    perform oauth_client_id from public.apps;
    raise exception 'anon ve oauth_client_id';
  exception when insufficient_privilege then null; end;
end $$;
reset role;

-- Una app con 4 valores no se puede publicar
do $$ begin
  begin
    perform public.registrar_app('mala','Mala','x','artenia','Ti',array['Ti','Au','Cl','Pr'],'#000000','https://x.com');
    raise exception 'se aceptaron 4 valores';
  exception when raise_exception then
    if sqlerrm like 'se aceptaron%' then raise; end if;
  end;
end $$;
\echo 'RLS y alta de apps: todo correcto'
