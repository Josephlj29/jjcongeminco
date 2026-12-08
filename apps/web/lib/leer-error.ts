/**
 * lib/leer-error.ts — Un solo lugar para traducir una respuesta HTTP fallida a
 * un mensaje para el usuario.
 *
 * Orden de prioridad:
 *  1. El `error` que manda nuestra API (mensaje de negocio, ya legible).
 *  2. 5xx sin mensaje → MENSAJE_SERVIDOR_SATURADO. Es el caso del Worker de
 *     Cloudflare que se pasa del límite de CPU (error 1102): responde 503 con
 *     una página HTML, sin JSON, y antes se veía como "Error 503".
 *  3. El fallback del llamador, o "Error N".
 *
 * El mensaje del 5xx NO promete que no se guardó nada: el corte puede llegar
 * después de que la BD confirmó el cambio (al armar la respuesta). Por eso pide
 * recargar y verificar antes de reintentar.
 */

export const MENSAJE_SERVIDOR_SATURADO =
  "El servidor no pudo responder (se saturó por un momento). Recarga la página y verifica antes de volver a intentarlo.";

export function mensajeDeError(status: number, body: unknown, fallback?: string): string {
  const error = (body as { error?: unknown } | null | undefined)?.error;
  if (typeof error === "string" && error.trim() !== "") return error;
  if (status >= 500) return MENSAJE_SERVIDOR_SATURADO;
  return fallback ?? `Error ${status}`;
}

export async function leerError(res: Response, fallback?: string): Promise<string> {
  const body = await res.json().catch(() => null);
  return mensajeDeError(res.status, body, fallback);
}
