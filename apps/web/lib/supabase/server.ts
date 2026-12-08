/**
 * lib/supabase/server.ts
 *
 * Cliente Supabase para Server Components y Route Handlers.
 * Usa @supabase/ssr para persistir la sesión en cookies (patrón oficial).
 *
 * GOTCHA: las tablas viven en los esquemas "inv" y "seg", NO en "public".
 * Siempre usa .schema("inv") o .schema("seg") antes de .from() / .rpc().
 */
import { createServerClient, type CookieOptions } from "@supabase/ssr";
import { cookies } from "next/headers";
import { mapearContextoUsuario, type ContextoUsuario } from "@/lib/contexto-usuario";

type CookieParaSetear = { name: string; value: string; options: CookieOptions };

export async function crearClienteServidor() {
  const cookieStore = await cookies();

  return createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll();
        },
        setAll(cookiesToSet: CookieParaSetear[]) {
          try {
            cookiesToSet.forEach(({ name, value, options }) =>
              cookieStore.set(name, value, options),
            );
          } catch {
            // setAll puede fallar en Server Components de solo lectura;
            // es seguro ignorarlo si el middleware refresca la sesión.
          }
        },
      },
    },
  );
}

/**
 * obtenerUsuario()
 *
 * Valida la sesión y carga el contexto del usuario (rol, módulos, almacenes de
 * consumo) en UNA sola llamada: seg.FnContextoUsuario (migración 0090).
 *
 * Por qué no hay auth.getUser(): el Worker de Cloudflare (plan gratuito) corta
 * las peticiones que pasan de 10 ms de CPU, y cada llamada a Supabase cuesta
 * CPU. Antes eran 4 por request (getUser + T_Usuario + 2 RPC). La validación no
 * se pierde: PostgREST verifica la firma y el vencimiento del JWT antes de
 * ejecutar la función, y auth.uid() sale de ese token. Token inválido → error
 * 401 de PostgREST → se lanza. Sin sesión o usuario inactivo → NULL → se lanza.
 *
 * Diferencia con getUser(): un token ya emitido sigue valiendo hasta que vence
 * (1 h por defecto) aunque se cierre la sesión en otro lado. La desactivación del
 * usuario sí corta al instante, porque la función filtra Estado = TRUE.
 */
export async function obtenerUsuario(): Promise<ContextoUsuario> {
  const supabase = await crearClienteServidor();
  const { data, error } = await supabase.schema("seg").rpc("FnContextoUsuario");
  if (error) throw new Error("Sin sesión activa");
  return mapearContextoUsuario(data);
}
