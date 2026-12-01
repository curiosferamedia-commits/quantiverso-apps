# [Br]anding v4 · cómo publicarlo

App estática (`index.html`) con un servidor mínimo en Node (`server/`), sin dependencias, que la sirve y hace de intermediario con la IA. La dirección, el modelo y la clave de la IA viven solo en el servidor: nunca llegan al navegador.

## Arrancar
```bash
cd apps/branding/v4
npm start            # o: node server/server.js  (Node 18 o superior)
```
Se abre en `http://localhost:3000`. También funciona abriendo `index.html` directamente, pero entonces siempre va sin IA. El logotipo y los iconos están en `marca/` (el servidor solo sirve esa carpeta además de la app).

## Variables de entorno (solo nombres)
| Variable | Para qué |
|---|---|
| `PORT` | Puerto (Render lo pone solo). |
| `IA_PROVEEDOR` | `openai` (por defecto, vale para Ollama y cualquier API compatible con OpenAI) o `anthropic` (Claude, respaldo). |
| `IA_URL` | Dirección base de la API, terminada en `/v1`. |
| `IA_MODELO` | Nombre del modelo. |
| `IA_CLAVE` | Clave o token, si el proveedor o el túnel la piden. Opcional. |
| `IA_TIMEOUT_MS` | Tiempo máximo de espera por respuesta (60000 por defecto). |
| `IA_ESFUERZO` | Solo Claude: esfuerzo del modelo (`low` por defecto). |
| `IA_LIMITE_IP` | Peticiones al chat por IP cada 10 minutos (20 por defecto). |
| `IA_LIMITE_DIA` | Peticiones al chat en total al día (300 por defecto). Al pasarlo, vuelve a respuestas de ejemplo. |

## Modo sin IA
Si `IA_URL` o `IA_MODELO` no están puestos, o el modelo no responde, la app sigue funcionando con sus respuestas de ejemplo. Arriba se ve **«Sin IA · respuestas de ejemplo»** y cada respuesta lleva «· ejemplo». Con modelo, la etiqueta pasa a **«IA conectada»**.

## Conectar Claude (API de Anthropic)
En Render: `IA_PROVEEDOR` = `anthropic`, `IA_MODELO` = `claude-opus-5-5` y `IA_CLAVE` = tu clave de API (se pone solo en Render, nunca en el código ni en el chat).

## Conectar el modelo local (Ollama)
1. En el PC: `ollama pull <modelo>` y deja Ollama escuchando (puerto 11434).
2. Expón ese puerto con un túnel (por ejemplo Cloudflare Tunnel) y, si puedes, protégelo con un token.
3. En Render, pon `IA_URL` = `https://<dirección-del-túnel>/v1`, `IA_MODELO` = `<modelo>` y, si el túnel pide token, `IA_CLAVE`.
4. Guarda: Render reinicia el servicio y la etiqueta cambia a «IA conectada».

## Qué hace la IA
- `/api/ia/marca`: con IA conectada, la marca entera (concepto, valores, colores, letras, iconos y nombres) sale de la idea del usuario y de sus imágenes. El modelo responde en JSON; el servidor lo valida (colores en hex, letras de una lista de Google Fonts, 5 valores con 3 satélites) y la app solo aplica lo que cambia, sin tocar lo bloqueado. Al escribir en una sección, solo cambia esa sección. Un documento de marca pegado en el chat manda tal cual.
- `/api/ia/chat`: respuestas a preguntas y respaldo si la propuesta no llega bien.
- Sin IA, la propuesta sale del diccionario de ejemplo de la app.

Para cambiar de proveedor solo se tocan esas variables. Toda la lógica está en `server/ia.js`; en el navegador hay una única capa, el objeto `IA` de `index.html`, que solo habla con `/api/ia/estado` y `/api/ia/chat`.

## Chat inicial
- De fondo, a pantalla completa, la ilustración del diseñador (`marca/disenador.jpg`); su cara es el avatar de los mensajes (`marca/disenador-cara.jpg`).
- La presentación son mensajes del diseñador que suben desde abajo, uno tras otro (sin animación si el sistema pide movimiento reducido).
- Los textos van en burbujas opacas y la etiqueta «Tu diseñador» sobre negro al 65 %: el contraste no depende de la imagen.
- Tras la idea del usuario no se salta solo de pantalla: aparece el botón «Definir valores», que abre Valores.

## Carga, datos y PDF
- Pantalla de carga con el logotipo completo; al terminar, el icono se encoge y vuela al header (solo icono) y el nombre se desvanece.
- No se guarda la marca en el navegador: cada vez que se entra se empieza de cero. Solo se recuerda el tema claro/oscuro (`br4t`).
- En Final, «Descargar PDF con todo» abre la impresión («Guardar como PDF»): portada con logotipo, nombre y descripción, el branding en texto y páginas con colores, letras, logotipos, botones y campos, formularios, ilustraciones y componentes. Siempre en tema claro.

## Lista de comprobación de la auditoría (repasar antes de cada fusión)
Para que no se vuelvan a perder arreglos. Comprueba cada punto a **390 px y 1440 px, en claro y en oscuro**.

**Accesibilidad (WCAG AA)**
- [ ] Texto normal 4,5:1; texto grande, iconos, bordes de campos y foco 3:1. Los campos usan `--line-ui`.
- [ ] El primario se oscurece solo en claro (`lightVariant`) y se aclara en oscuro (`darkVariant`). Secundario y terciario avisan si no llegan a 4,5:1 como texto.
- [ ] Foco visible de 3 px con el color de texto; todo se puede usar con teclado.
- [ ] Texto mínimo de 12 px, cuerpo de 16 px; objetivos táctiles de 44 px.
- [ ] El color nunca va solo: los avisos llevan icono y texto.

**Estructura y flujo**
- [ ] Una acción primaria por pantalla: «Validar y seguir» / «Ir a …» en color de marca; «Otra propuesta» neutra. Nunca una X roja para algo que no borra.
- [ ] Sin pantallas de «Empezar»: la explicación va plegada en «Qué es… y cómo funciona».
- [ ] Barra de progreso y «Paso X de 11»; desde 1100 px, panel «Tu marca hasta ahora».
- [ ] Avisos por encima de la barra de acciones, con «Deshacer».
- [ ] Logotipo [Br]anding fijo en la cabecera (emblema + palabra), con el nombre de la marca al lado como etiqueta.

**Datos del usuario**
- [ ] Candados y ajustes a mano se conservan al escribir en el chat o en una sección (`rebase` + `keepLocked`). Solo «Otra propuesta» cambia lo no bloqueado.
- [ ] Imágenes de referencia: cuentan aunque tengan uno o dos colores o se escriba un color; el gris del fondo no pasa a primario. Con IA conectada, el modelo recibe la imagen.

**Movimiento**
- [ ] El cambio de paleta y de modo se funde (`@property` en `--p`, `--s`, `--t`…); los bloques de cada sección entran en cascada; con «reducir movimiento», todo es instantáneo.
- [ ] Satélites de Valores visibles siempre en pequeño (y a 14 px en la leyenda).

**Sin IA**
- [ ] La app funciona sin servidor ni modelo, con «Sin IA» en la cabecera y «· ejemplo» en cada respuesta.
