"use strict";
/* Única capa de acceso a la IA. El resto del código solo usa estado() y chat().
   Todo sale de variables de entorno; nada de esto llega al navegador.
   Proveedores:
   - "openai" (por defecto): cualquier API compatible con OpenAI (Ollama, LM Studio, OpenAI, Groq…).
     Para Ollama: IA_URL = http://<host>:11434/v1
   - "anthropic": API de Claude (respaldo). IA_URL por defecto https://api.anthropic.com/v1 */

const cfg = {
  proveedor: (process.env.IA_PROVEEDOR || 'openai').toLowerCase(),
  url: (process.env.IA_URL || '').replace(/\/+$/, ''),
  modelo: process.env.IA_MODELO || '',
  clave: process.env.IA_CLAVE || '',
  timeout: Number(process.env.IA_TIMEOUT_MS) || 60000
};
if (cfg.proveedor === 'anthropic' && !cfg.url) cfg.url = 'https://api.anthropic.com/v1';

const configurada = () => Boolean(cfg.url && cfg.modelo);

async function pedir(ruta, opciones = {}, ms = cfg.timeout) {
  const ctl = new AbortController();
  const t = setTimeout(() => ctl.abort(), ms);
  try {
    const r = await fetch(cfg.url + ruta, { ...opciones, signal: ctl.signal });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    return await r.json();
  } finally { clearTimeout(t); }
}

const PROVEEDORES = {
  openai: {
    cabeceras: () => ({ 'Content-Type': 'application/json', ...(cfg.clave ? { Authorization: 'Bearer ' + cfg.clave } : {}) }),
    async ping() { await pedir('/models', { headers: this.cabeceras() }, 4000); },
    async chat(sistema, mensajes) {
      const j = await pedir('/chat/completions', {
        method: 'POST', headers: this.cabeceras(),
        body: JSON.stringify({ model: cfg.modelo, stream: false, messages: [{ role: 'system', content: sistema }, ...mensajes] })
      });
      return j.choices && j.choices[0] && j.choices[0].message && j.choices[0].message.content;
    }
  },
  anthropic: {
    cabeceras: () => ({ 'Content-Type': 'application/json', 'x-api-key': cfg.clave, 'anthropic-version': '2023-06-01' }),
    async ping() { await pedir('/models', { headers: this.cabeceras() }, 4000); },
    async chat(sistema, mensajes) {
      const j = await pedir('/messages', {
        method: 'POST', headers: this.cabeceras(),
        /* Respuestas de chat cortas: esfuerzo bajo para ahorrar tokens y tiempo */
        body: JSON.stringify({ model: cfg.modelo, max_tokens: 2048, system: sistema, messages: mensajes, output_config: { effort: process.env.IA_ESFUERZO || 'low' } })
      });
      if (j.stop_reason === 'refusal') return null;
      return (j.content || []).filter(b => b.type === 'text').map(b => b.text).join('\n');
    }
  }
};
const prov = () => PROVEEDORES[cfg.proveedor] || PROVEEDORES.openai;

/* El estado se cachea 30 s para no llamar al modelo en cada visita */
let cache = { t: 0, activa: false };
async function estado() {
  if (!configurada()) return { activa: false };
  if (Date.now() - cache.t < 30000) return { activa: cache.activa, modelo: cache.activa ? cfg.modelo : undefined };
  let activa = false;
  try { await prov().ping(); activa = true; } catch (e) { activa = false; }
  cache = { t: Date.now(), activa };
  return { activa, modelo: activa ? cfg.modelo : undefined };
}

async function chat(sistema, mensajes) {
  if (!configurada()) return null;
  try {
    const texto = await prov().chat(sistema, mensajes);
    cache = { t: Date.now(), activa: true };
    return texto ? String(texto).trim() : null;
  } catch (e) {
    cache = { t: Date.now(), activa: false };
    console.warn('[ia] sin respuesta del modelo:', e.message);
    return null;
  }
}

module.exports = { estado, chat };
