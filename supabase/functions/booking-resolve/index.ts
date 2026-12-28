// Resolves public Booking.com share links only. It never scrapes hotel pages,
// reads Booking accounts, accesses a database, or accepts arbitrary URL targets.
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Max-Age': '600',
  'Content-Type': 'application/json; charset=utf-8',
  'Cache-Control': 'no-store',
};
const ALLOWED_QUERY = new Set(['checkin','checkout','group_adults','group_children','no_rooms','selected_currency','lang']);
const SHARE_PATH = /^\/Share-([A-Za-z0-9_-]{1,80})\/?$/i;
const HOTEL_PATH = /^\/(?:app_link\/)?hotel\/[a-z]{2}\/[^/]+\.html\/?$/i;
const cache = new Map<string,{url:string,expires:number}>();
const CACHE_TTL = 5 * 60 * 1000;
function bookingURL(raw: unknown): URL | null {
  if (typeof raw !== 'string' || raw.length > 2000) return null;
  try { const u = new URL(raw.trim()); return u.protocol === 'https:' && ['booking.com','www.booking.com'].includes(u.hostname) && !u.port && !u.username && !u.password ? u : null; }
  catch { return null; }
}
function canonicalHotel(u: URL): string | null {
  if (!HOTEL_PATH.test(u.pathname)) return null;
  const out = new URL('https://www.booking.com' + u.pathname.replace(/^\/app_link\//i,'/').replace(/\/$/,''));
  for (const [k,v] of u.searchParams) if (ALLOWED_QUERY.has(k) && v.length <= 100) out.searchParams.set(k,v);
  return out.href;
}
export async function resolveBookingURL(raw: unknown, fetcher: typeof fetch = fetch): Promise<string> {
  const start = bookingURL(raw);
  if (!start) throw new Error('Solo se aceptan enlaces HTTPS de Booking.com.');
  const full = canonicalHotel(start); if (full) return full;
  const match = start.pathname.match(SHARE_PATH);
  if (!match) throw new Error('El enlace no es una ficha de hotel ni un enlace Share de Booking.');
  const share = `https://www.booking.com/Share-${match[1]}`;
  const hit = cache.get(share); if (hit && hit.expires > Date.now()) return hit.url;
  let current = new URL(share);
  const seen = new Set<string>();
  for (let hop=0; hop<4; hop++) {
    if (seen.has(current.href)) break; seen.add(current.href);
    // GET with manual redirects only: the redirect carries the hotel URL and dates.
    const response = await fetcher(current.href, { method:'GET', redirect:'manual', headers:{ 'User-Agent':'TravelTogether/1.0', 'Accept':'text/html' }, signal:AbortSignal.timeout(7000) });
    const location = response.headers.get('location');
    try { await response.body?.cancel(); } catch { /* No response body is needed. */ }
    if (response.status < 300 || response.status >= 400 || !location) break;
    const next = bookingURL(new URL(location,current).href); if (!next) throw new Error('Booking devolvió una redirección no admitida.');
    const result = canonicalHotel(next);
    if (result) { if(cache.size>=100) cache.delete(cache.keys().next().value!);cache.set(share,{url:result,expires:Date.now()+CACHE_TTL});return result; }
    // Never follow arbitrary Booking paths, payment URLs or off-domain redirects.
    if (!SHARE_PATH.test(next.pathname)) break;
    current = new URL('https://www.booking.com' + next.pathname);
  }
  throw new Error('Booking no devolvió la ficha del alojamiento. Prueba a abrir el enlace y copiar la URL completa.');
}
function response(data:unknown,status=200){return new Response(JSON.stringify(data),{status,headers:CORS});}
export async function handler(req: Request): Promise<Response> {
  if(req.method==='OPTIONS')return new Response(null,{status:204,headers:CORS});
  if(req.method!=='POST')return response({error:'Método no permitido.'},405);
  try{
    const text=await req.text();if(text.length>2500)return response({error:'Petición demasiado grande.'},413);
    const data=JSON.parse(text);const url=await resolveBookingURL(data?.url);return response({url});
  }catch(error){return response({error:error instanceof Error?error.message:'No se pudo resolver el enlace.'},400);}
}
// verify_jwt is enabled at the Supabase gateway. The prototype uses a public
// publishable/anon key; this endpoint deliberately never handles private data.
if(typeof Deno!=='undefined')Deno.serve(handler);
