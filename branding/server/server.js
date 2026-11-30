"use strict";
/* Servidor mínimo del asistente de branding: sirve index.html y hace de intermediario con la IA.
   Sin dependencias (Node 18 o superior). La dirección, el modelo y la clave de la IA viven solo aquí. */
const http = require('http');
const fs = require('fs');
const path = require('path');
const ia = require('./ia');

const PORT = Number(process.env.PORT) || 3000;
const HTML = path.join(__dirname, '..', 'index.html');
const MARCA = path.join(__dirname, '..', 'marca');
/* Hasta 3 imágenes de referencia (JPEG de 640 px, unos 60 KB cada una) más el texto */
const MAX_BODY = 1536 * 1024;
const MAX_IMG = 3, MAX_IMG_BYTES = 450 * 1024;

/* Límites para que nadie gaste el modelo desde la URL pública:
   por dirección IP (IA_LIMITE_IP peticiones cada 10 min) y en total al día (IA_LIMITE_DIA). */
const LIM_IP = Number(process.env.IA_LIMITE_IP) || 20;
const LIM_DIA = Number(process.env.IA_LIMITE_DIA) || 300;
const porIP = new Map();
let dia = { fecha: '', n: 0 };
function permitido(req) {
  const ip = String(req.headers['x-forwarded-for'] || req.socket.remoteAddress || '').split(',')[0].trim();
  const ahora = Date.now(), hoy = new Date().toISOString().slice(0, 10);
  if (dia.fecha !== hoy) dia = { fecha: hoy, n: 0 };
  if (dia.n >= LIM_DIA) return false;
  const lista = (porIP.get(ip) || []).filter(t => ahora - t < 600000);
  if (lista.length >= LIM_IP) { porIP.set(ip, lista); return false; }
  lista.push(ahora); porIP.set(ip, lista); dia.n++;
  if (porIP.size > 5000) porIP.clear();
  return true;
}

const SISTEMA = 'Eres el asistente de marca de la app [Br]anding. Respondes siempre en español, en 2 a 4 frases cortas, ' +
  'claras y amables, sin listas largas. Puedes usar **negrita**. La app ya ha calculado una propuesta de branding; ' +
  'coméntala y explícala con tus palabras, sin inventar colores, letras ni nombres distintos de los que te pasan. ' +
  'Si te llega una imagen de referencia, mírala: di en una frase qué transmite y cómo encaja con la propuesta.';

/* Propuesta de marca completa a partir de la idea del usuario. La app la valida y la mezcla con lo bloqueado. */
const LETRAS = ['Fraunces','Work Sans','Space Grotesk','Inter','Sora','DM Sans','Bricolage Grotesque','Nunito','DM Serif Display','Nunito Sans',
  'Playfair Display','Manrope','Cormorant Garamond','Jost','Fredoka','Libre Baskerville','Source Sans 3','Young Serif','Karla','Bebas Neue','Barlow',
  'Lexend','Atkinson Hyperlegible','Baloo 2','Syne','Unbounded','Inter Tight','Outfit','Poppins','Montserrat','Raleway','Lora','Merriweather',
  'Rubik','Archivo','Plus Jakarta Sans','Oswald','Abril Fatface','Caveat','Righteous','Quicksand','Josefin Sans','Space Mono','IBM Plex Sans',
  'Libre Franklin','Crimson Pro','Chivo','Figtree','Red Hat Display','Literata','Anton','Pacifico','Comfortaa','Urbanist'];
const PROMPT_MARCA = 'Eres el asistente de marca de la app [Br]anding: un experto en branding, teoría y psicología del color y tipografía. ' +
  'A partir de la idea del usuario (y de sus imágenes, si las hay) propones una identidad de marca PENSADA PARA ESA IDEA: nada genérico ni repetido. ' +
  'Responde SOLO con un objeto JSON válido, sin texto antes ni después, con esta forma exacta:\n' +
  '{"mensaje":"2 a 4 frases cortas en español explicando la propuesta, puedes usar **negrita**",' +
  '"marca":{"sector":"…","personalidad":"sinceridad|emoción|competencia|sofisticación|rudeza","concepto":"una o dos palabras, el concepto central",' +
  '"valores":[{"nombre":"…","satelites":["…","…","…"]}, …5 valores],' +
  '"colores":{"primario":"#RRGGBB","secundario":"#RRGGBB","terciario":"#RRGGBB"},' +
  '"letras":{"display":"…","texto":"…"},"iconos":{"familia":"Rounded|Outlined|Sharp|Lucide|FontAwesome","modo":"line|fill|duo"},' +
  '"nombres":["…","…","…"],"nombre":null}}\n' +
  'Reglas: textos en español; concepto, valores y satélites de 24 caracteres como mucho; exactamente 5 valores con 3 satélites cada uno; ' +
  'los colores salen de los valores y del sector (el primario debe poder usarse en botones con texto blanco o negro); ' +
  'si el usuario nombra colores, úsalos; si hay imagen o colores de imagen, básate en ellos; ' +
  'las letras, elegidas SOLO de esta lista de Google Fonts: ' + LETRAS.join(', ') + '; display y texto distintas y que combinen; ' +
  '"nombre" solo si el usuario ya dijo cómo se llama, si no null, y propón 3 nombres cortos y originales en "nombres". ' +
  'Si te paso la marca actual, cambia SOLO lo que pida el último mensaje y devuelve el resto igual.';

function extraerJSON(texto) {
  if (!texto) return null;
  const a = texto.indexOf('{'), z = texto.lastIndexOf('}');
  if (a < 0 || z <= a) return null;
  try { return JSON.parse(texto.slice(a, z + 1)); } catch (e) { return null; }
}
const corto = (x, n) => typeof x === 'string' && x.trim() ? x.trim().slice(0, n) : null;
const hex = x => typeof x === 'string' && /^#[0-9a-f]{6}$/i.test(x.trim()) ? x.trim().toLowerCase() : null;
/* Solo pasa lo que tiene la forma correcta; lo demás se queda fuera y la app usa lo suyo */
function validarMarca(m) {
  if (!m || typeof m !== 'object') return null;
  const out = {};
  const s = corto(m.sector, 40); if (s) out.sector = s;
  const pe = corto(m.personalidad, 20); if (pe) out.personalidad = pe;
  const c = corto(m.concepto, 24); if (c) out.concepto = c;
  if (Array.isArray(m.valores)) {
    const v = m.valores.map(x => x && corto(x.nombre, 24) ? [corto(x.nombre, 24), (Array.isArray(x.satelites) ? x.satelites : []).map(y => corto(y, 24)).filter(Boolean).slice(0, 3)] : null)
      .filter(x => x && x[1].length === 3).slice(0, 5);
    if (v.length >= 3) out.valores = v;
  }
  if (m.colores) { const p = [hex(m.colores.primario), hex(m.colores.secundario), hex(m.colores.terciario)]; if (p.every(Boolean)) out.colores = p; }
  if (m.letras) { const d = LETRAS.find(f => f === m.letras.display), t = LETRAS.find(f => f === m.letras.texto); if (d && t && d !== t) out.letras = [d, t]; }
  if (m.iconos) { const f = ['Rounded', 'Outlined', 'Sharp', 'Lucide', 'FontAwesome'].find(x => x === m.iconos.familia), md = ['line', 'fill', 'duo'].find(x => x === m.iconos.modo); if (f && md) out.iconos = [f, md]; }
  if (Array.isArray(m.nombres)) { const n = m.nombres.map(x => corto(x, 30)).filter(Boolean).slice(0, 4); if (n.length) out.nombres = n; }
  const nm = corto(m.nombre, 30); if (nm) out.nombre = nm;
  return Object.keys(out).length ? out : null;
}

/* Imágenes: solo data URL de JPEG, PNG o WebP, como mucho 3 y de tamaño acotado */
function imagenes(lista) {
  if (!Array.isArray(lista)) return [];
  return lista.filter(u => typeof u === 'string' && u.length <= MAX_IMG_BYTES * 1.4)
    .map(u => u.match(/^data:(image\/(?:jpeg|png|webp));base64,([A-Za-z0-9+/=]+)$/))
    .filter(Boolean).slice(0, MAX_IMG).map(m => ({ tipo: m[1], datos: m[2] }));
}

function enviar(res, code, body, tipo = 'application/json; charset=utf-8') {
  res.writeHead(code, { 'Content-Type': tipo, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
  res.end(typeof body === 'string' || Buffer.isBuffer(body) ? body : JSON.stringify(body));
}

function leerJSON(req) {
  return new Promise((ok, ko) => {
    let n = 0; const partes = [];
    req.on('data', c => { n += c.length; if (n > MAX_BODY) { ko(new Error('grande')); req.destroy(); } else partes.push(c); });
    req.on('end', () => { try { ok(JSON.parse(Buffer.concat(partes).toString('utf8') || '{}')); } catch (e) { ko(e); } });
    req.on('error', ko);
  });
}

/* Solo se aceptan mensajes de usuario y asistente, con texto, y los 20 últimos */
function limpiar(mensajes) {
  if (!Array.isArray(mensajes)) return [];
  return mensajes
    .filter(m => m && (m.role === 'user' || m.role === 'assistant') && typeof m.content === 'string' && m.content.trim())
    .slice(-20)
    .map(m => ({ role: m.role, content: m.content.slice(0, 4000) }));
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  try {
    if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/index.html')) {
      return enviar(res, 200, fs.readFileSync(HTML), 'text/html; charset=utf-8');
    }
    /* Logotipo e iconos de la app: solo archivos de la carpeta marca/ */
    const m = req.method === 'GET' && url.pathname.match(/^\/marca\/([a-z0-9-]+\.(png|jpg|svg))$/);
    if (m) {
      const f = path.join(MARCA, m[1]);
      if (!fs.existsSync(f)) return enviar(res, 404, { error: 'no encontrado' });
      res.writeHead(200, { 'Content-Type': { png: 'image/png', jpg: 'image/jpeg', svg: 'image/svg+xml' }[m[2]], 'Cache-Control': 'public, max-age=86400', 'X-Content-Type-Options': 'nosniff' });
      return res.end(fs.readFileSync(f));
    }
    if (req.method === 'GET' && url.pathname === '/api/ia/estado') {
      return enviar(res, 200, await ia.estado());
    }
    if (req.method === 'POST' && url.pathname === '/api/ia/chat') {
      const body = await leerJSON(req).catch(() => null);
      if (!body) return enviar(res, 400, { error: 'petición no válida' });
      const mensajes = limpiar(body.messages);
      if (!mensajes.length || mensajes[mensajes.length - 1].role !== 'user') return enviar(res, 400, { error: 'faltan mensajes' });
      /* Sin cupo: la app sigue con sus respuestas de ejemplo */
      if (!permitido(req)) return enviar(res, 200, { activa: false, limite: true });
      const contexto = typeof body.contexto === 'string' ? '\n\nPropuesta actual de la app:\n' + body.contexto.slice(0, 4000) : '';
      const texto = await ia.chat(SISTEMA + contexto, mensajes, imagenes(body.imagenes));
      return enviar(res, 200, texto ? { activa: true, texto } : { activa: false });
    }
    if (req.method === 'POST' && url.pathname === '/api/ia/marca') {
      const body = await leerJSON(req).catch(() => null);
      if (!body) return enviar(res, 400, { error: 'petición no válida' });
      const mensajes = limpiar(body.messages);
      if (!mensajes.length || mensajes[mensajes.length - 1].role !== 'user') return enviar(res, 400, { error: 'faltan mensajes' });
      if (!permitido(req)) return enviar(res, 200, { activa: false, limite: true });
      const extra = typeof body.contexto === 'string' ? '\n\nDatos de la app:\n' + body.contexto.slice(0, 6000) : '';
      const texto = await ia.chat(PROMPT_MARCA + extra, mensajes, imagenes(body.imagenes), true);
      const j = extraerJSON(texto), marca = j && validarMarca(j.marca);
      if (!marca) return enviar(res, 200, { activa: Boolean(texto), marca: null });
      return enviar(res, 200, { activa: true, marca, texto: corto(j.mensaje, 1200) });
    }
    if (req.method === 'GET' && url.pathname === '/salud') return enviar(res, 200, { ok: true });
    enviar(res, 404, { error: 'no encontrado' });
  } catch (e) {
    console.error(e);
    enviar(res, 500, { error: 'error interno' });
  }
});

server.listen(PORT, () => console.log(`[Br]anding en http://localhost:${PORT}`));
