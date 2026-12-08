/**
 * middleware.ts
 *
 * Patrón oficial de @supabase/ssr para Next.js:
 * refresca la sesión del usuario en cada request para que los
 * Server Components reciban siempre un token válido.
 *
 * Rutas públicas: /login y las rutas de API (las API se autentican internamente).
 *
 * /api queda FUERA del matcher: cada Route Handler ya valida la sesión con
 * obtenerUsuario(), y el cliente de Supabase del handler refresca el token si
 * venció. Pasarlo también por acá duplicaba una llamada al servidor de Auth en
 * cada request, y el Worker de Cloudflare (plan gratuito) corta a los 10 ms de CPU.
 */
import { createServerClient, type CookieOptions } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";

type CookieParaSetear = { name: string; value: string; options: CookieOptions };

export async function middleware(request: NextRequest) {
  let supabaseResponse = NextResponse.next({
    request,
  });

  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return request.cookies.getAll();
        },
        setAll(cookiesToSet: CookieParaSetear[]) {
          cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
          supabaseResponse = NextResponse.next({ request });
          cookiesToSet.forEach(({ name, value, options }) =>
            supabaseResponse.cookies.set(name, value, options),
          );
        },
      },
    },
  );

  // IMPORTANTE: no ejecutar código entre createServerClient y auth.getUser()
  // ya que puede romper el refresco de sesión.
  await supabase.auth.getUser();

  return supabaseResponse;
}

export const config = {
  matcher: [
    // Excluir /api (se autentica sola), archivos estáticos y rutas de Next internals
    "/((?!api/|_next/static|_next/image|favicon.ico|.*\\.(?:svg|png|jpg|jpeg|gif|webp)$).*)",
  ],
};
