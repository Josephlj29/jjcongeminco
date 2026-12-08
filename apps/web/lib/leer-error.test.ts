import { describe, it, expect } from "vitest";
import { leerError, mensajeDeError, MENSAJE_SERVIDOR_SATURADO } from "./leer-error";

describe("mensajeDeError", () => {
  it("usa el mensaje de la API cuando viene en el body", () => {
    expect(mensajeDeError(409, { error: "Stock insuficiente" })).toBe("Stock insuficiente");
  });

  it("también respeta el mensaje de la API en un 500 propio", () => {
    expect(mensajeDeError(500, { error: "fallo de la BD" })).toBe("fallo de la BD");
  });

  it("5xx sin mensaje (corte de Cloudflare) → mensaje legible, no 'Error 503'", () => {
    expect(mensajeDeError(503, {})).toBe(MENSAJE_SERVIDOR_SATURADO);
    expect(mensajeDeError(503, null)).toBe(MENSAJE_SERVIDOR_SATURADO);
  });

  it("4xx sin mensaje → fallback o 'Error N'", () => {
    expect(mensajeDeError(404, {})).toBe("Error 404");
    expect(mensajeDeError(404, {}, "Error 404 al cargar kardex")).toBe("Error 404 al cargar kardex");
  });

  it("ignora un error que no es texto", () => {
    expect(mensajeDeError(400, { error: { campo: "x" } })).toBe("Error 400");
  });
});

describe("leerError", () => {
  it("lee el JSON de error de la API", async () => {
    const res = new Response(JSON.stringify({ error: "No tienes permiso" }), { status: 403 });
    expect(await leerError(res)).toBe("No tienes permiso");
  });

  it("503 con HTML de Cloudflare → mensaje legible", async () => {
    const res = new Response("<html>Error 1102 Worker exceeded resource limits</html>", {
      status: 503,
      headers: { "Content-Type": "text/html" },
    });
    expect(await leerError(res)).toBe(MENSAJE_SERVIDOR_SATURADO);
  });

  it("4xx sin JSON → fallback", async () => {
    const res = new Response("not found", { status: 404 });
    expect(await leerError(res, "Error 404 al cargar saldos")).toBe("Error 404 al cargar saldos");
  });
});
