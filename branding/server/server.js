"use strict";
/* Servidor mínimo del asistente de branding: sirve index.html y hace de intermediario con la IA.
   Sin dependencias (Node 18 o superior). La dirección, el modelo y la clave de la IA viven solo aquí. */
const http = require('http');
const fs = require('fs');
const path = require('path');
const ia = require('./ia');

const PORT = Number(process.env.PORT) || 3000;
const HTML = path.join(__dirname, '..', 'index.html');
const MAX_BODY = 64 * 1024;

const SISTEMA = 'Eres el asistente de marca de la app [Br]anding. Respondes siempre en español, en 2 a 4 frases cortas, ' +
  'claras y amables, sin listas largas. Puedes usar **negrita**. La app ya ha calculado una propuesta de branding; ' +
  'coméntala y explícala con tus palabras, sin inventar colores, letras ni nombres distintos de los que te pasan.';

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
    if (req.method === 'GET' && url.pathname === '/api/ia/estado') {
      return enviar(res, 200, await ia.estado());
    }
    if (req.method === 'POST' && url.pathname === '/api/ia/chat') {
      const body = await leerJSON(req).catch(() => null);
      if (!body) return enviar(res, 400, { error: 'petición no válida' });
      const mensajes = limpiar(body.messages);
      if (!mensajes.length || mensajes[mensajes.length - 1].role !== 'user') return enviar(res, 400, { error: 'faltan mensajes' });
      const contexto = typeof body.contexto === 'string' ? '\n\nPropuesta actual de la app:\n' + body.contexto.slice(0, 4000) : '';
      const texto = await ia.chat(SISTEMA + contexto, mensajes);
      return enviar(res, 200, texto ? { activa: true, texto } : { activa: false });
    }
    if (req.method === 'GET' && url.pathname === '/salud') return enviar(res, 200, { ok: true });
    enviar(res, 404, { error: 'no encontrado' });
  } catch (e) {
    console.error(e);
    enviar(res, 500, { error: 'error interno' });
  }
});

server.listen(PORT, () => console.log(`[Br]anding en http://localhost:${PORT}`));
