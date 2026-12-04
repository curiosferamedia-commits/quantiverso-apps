# Base de datos global de Quantiverso

Un proyecto de Supabase por entorno, región UE. Desarrollo: `quantiverso-dev` (ref `depkqnjhubnennrydoqq`, Frankfurt), con las 6 migraciones aplicadas el 2026-12-04. Staging y producción, más adelante. Es la base de datos madre del ecosistema: cuentas (Identity Provider) y registro de apps. Cada app tiene su propia base y se conecta a esta con "Entrar con Quantiverso".

## Migraciones

| Migración | Qué hace |
|---|---|
| `20261204122327_cuenta_quantiverso` | Perfiles, roles globales, consentimientos por app y borrados de cuenta |
| `20261204122342_registro_apps` | Partículas, sistemas solares, apps, sus 5 valores, métricas públicas y vista `apps_publicas` |
| `20261204122359_admin_alta_apps` | Perfil con nombre y foto de Google, rol `admin_quantiverso`, `registrar_app()` y catálogo de partículas |
| `20261204122408_cerrar_crear_perfil` | Nadie puede llamar a `crear_perfil` por la API (solo el trigger) |
| `20261204144924_perfil_ampliado` | Apellidos, teléfono y configuración inicial en el perfil; `poblacion()` con el número real de cuentas |
| `20261204152053_permisos_api` | Permisos explícitos de la API por tabla (Supabase ya no los da por defecto) y fuera TRUNCATE |

RLS en todas las tablas. Pruebas: `supabase/tests/ejecutar.sh` (Postgres 16 local con un stub de Supabase); corren en el CI en cada PR que toque `supabase/`.

## Dar de alta la primera app

Desde el editor SQL de Supabase (o como admin conectado):

```sql
insert into public.sistemas_solares (slug, nombre, categoria, dominio, color)
values ('mi-sistema', 'Mi sistema', 'Categoría', null, '#bcb3fa');

select public.registrar_app(
  'mi-app', 'Mi app', 'Qué hace, en una frase.',
  'mi-sistema', 'Ti', array['Ti','Au','Cl','Pr','S'],   -- partícula principal y sus 5 valores
  '#7b8cde', 'https://mi-app.onrender.com');

update public.apps set estado = 'publicada' where slug = 'mi-app';
```

## Login

- Google y email con contraseña en Supabase Auth. Sesión solo en memoria (`persistSession: false`): nada se guarda en el navegador.
- Datos personales y su anonimización: `supabase/anonimizar.sql`.
