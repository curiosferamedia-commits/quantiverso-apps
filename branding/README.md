# [Br]anding v4 · cómo publicarlo

App estática (`index.html`) con un servidor mínimo en Node (`server/`), sin dependencias, que la sirve y hace de intermediario con la IA. La dirección, el modelo y la clave de la IA viven solo en el servidor: nunca llegan al navegador.

## Arrancar
```bash
cd apps/branding/v4
npm start            # o: node server/server.js  (Node 18 o superior)
```
Se abre en `http://localhost:3000`. También funciona abriendo `index.html` directamente, pero entonces siempre va sin IA.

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

Para cambiar de proveedor solo se tocan esas variables. Toda la lógica está en `server/ia.js`; en el navegador hay una única capa, el objeto `IA` de `index.html`, que solo habla con `/api/ia/estado` y `/api/ia/chat`.
