// Brisa · Función "send-push"
// Envía notificaciones push a los celulares aunque la app esté cerrada.
// La llama la base de datos (ver supabase/push.sql) cuando:
//   - alguien pide ayuda (urgente o normal)  -> avisa a coordinación, médicos, guardavidas y DEV
//   - se activa un protocolo de emergencia   -> avisa a TODO el personal (con modo guardia activo: solo a DEV)
//   - empieza o termina el modo guardia      -> avisa al personal (no a DEV)
//   - se activa un "Momento" (¡MOMENTO PILETA!) -> avisa a todo el personal
//   - alguien toca "Probar aviso" en Ajustes  -> le llega solo a esa persona, unos segundos después
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const SUP = ["DEV", "COORD_GENERAL", "COORD_ESCUELA", "MEDICO", "GUARDAVIDAS"];
const env = (k: string) => Deno.env.get(k) ?? "";

webpush.setVapidDetails(env("VAPID_SUBJECT"), env("VAPID_PUBLIC_KEY"), env("VAPID_PRIVATE_KEY"));
const db = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"));

Deno.serve(async (req) => {
  if (req.method !== "POST" || req.headers.get("x-push-secret") !== env("PUSH_HOOK_SECRET")) {
    return new Response("No autorizado", { status: 401 });
  }
  let body: { type?: string; id?: unknown; user?: unknown } = {};
  try { body = await req.json(); } catch { /* cuerpo vacío */ }

  let roles: string[] | null = null;
  let onlyUser: string | null = null;
  let msg: Record<string, unknown> | null = null;

  if (body.type === "help") {
    const { data: h } = await db.from("helps").select("*").eq("id", body.id).maybeSingle();
    if (!h || h.st !== "Pendiente") return Response.json({ sent: 0, motivo: "sin solicitud pendiente" });
    const urg = h.pri === "Urgente";
    roles = SUP;
    msg = {
      title: urg ? "🚨 ALERTA URGENTE" : "Nueva solicitud de ayuda",
      body: `${h.type} · ${h.who}: ${h.det}`,
      tag: urg ? "urgente" : `ayuda-${h.id}`,
      urgent: urg,
    };
  } else if (body.type === "protocol") {
    const { data: s } = await db.from("site_alerts").select("*").eq("kind", "protocolo").maybeSingle();
    if (!s?.active) return Response.json({ sent: 0, motivo: "protocolo apagado" });
    // Durante el modo guardia el protocolo es una prueba: solo se avisa a los desarrolladores
    const { data: g } = await db.from("site_alerts").select("active").eq("kind", "guardia").maybeSingle();
    if (g?.active) roles = ["DEV"];
    msg = { title: "⚠ PROTOCOLO ACTIVADO", body: `${s.title ?? "Emergencia"} — abrí Brisa ahora.`, tag: "protocolo", urgent: true };
  } else if (body.type === "ping") {
    // Llamado desde el Laboratorio DEV: "mirá la app"
    const { data: pg } = await db.from("pings").select("*").eq("id", body.id).maybeSingle();
    if (!pg) return Response.json({ sent: 0, motivo: "sin llamado" });
    if (pg.kind === "material") {
      // Pedido de material: a los encargados de material y a los desarrolladores
      roles = (pg.roles ?? []).filter((r: string) => typeof r === "string");
      if (!roles.length) return Response.json({ sent: 0, motivo: "sin destinatarios" });
      const txt = String(pg.message ?? "").replace(/\s*\n\s*/g, " · ").trim();
      msg = {
        title: "📦 Piden material",
        body: (txt.length > 170 ? txt.slice(0, 170) + "…" : txt) + (pg.by_name ? ` — pide ${pg.by_name}` : ""),
        tag: `llamado-${pg.id}`, urgent: true,
      };
    } else if (pg.kind === "medico") {
      // Llamado a la doctora: el mensaje completo se lee en la app; acá va el comienzo
      roles = ["MEDICO"];
      const txt = String(pg.message ?? "").replace(/\s+/g, " ").trim();
      msg = {
        title: "🩺 Coordinación te necesita",
        body: txt.length > 170 ? txt.slice(0, 170) + "… (abrí Brisa para leer todo)" : (txt || "Abrí Brisa ahora."),
        tag: `llamado-${pg.id}`, urgent: true,
      };
    } else {
    const one = !!pg.to_user; // a una sola persona: todo en singular
    if (one) onlyUser = String(pg.to_user);
    else {
      roles = (pg.roles ?? []).filter((r: string) => typeof r === "string");
      if (!roles.length) return Response.json({ sent: 0, motivo: "sin destinatarios" });
    }
    msg = one
      ? { title: "📣 Coordinación te llama", body: pg.message ? `${pg.message} — abrí Brisa ahora.` : "Abrí Brisa ahora, tenés algo para mirar.", tag: `llamado-${pg.id}`, urgent: true }
      : { title: "📣 Coordinación los llama", body: pg.message ? `${pg.message} — abran Brisa ahora.` : "Abran Brisa ahora, tienen algo para mirar.", tag: `llamado-${pg.id}`, urgent: true };
    }
  } else if (body.type === "moment") {
    // "Momentos" (por ejemplo ¡MOMENTO PILETA!): a todo el personal; con modo guardia activo, solo a DEV
    const { data: m } = await db.from("moments").select("*").eq("id", body.id).maybeSingle();
    if (!m || !m.active) return Response.json({ sent: 0, motivo: "sin momento activo" });
    const { data: g } = await db.from("site_alerts").select("active").eq("kind", "guardia").maybeSingle();
    roles = g?.active ? ["DEV"] : ["DEV", "COORD_GENERAL", "COORD_ESCUELA", "PROFESOR", "MONITOR", "MEDICO", "GUARDAVIDAS", "ENCARGADO_MATERIAL"];
    const t = String(m.title ?? "Momento").toUpperCase();
    msg = {
      title: `${m.emoji ?? "🎉"} ¡${t}!`,
      body: m.message ?? (m.place ? `Todos a: ${m.place}` : "Abrí Brisa para verlo."),
      tag: `momento-${m.id}`, urgent: false,
    };
  } else if (body.type === "guardia") {
    // Empieza o termina el horario de guardia: se avisa al personal (los desarrolladores ya lo saben)
    const { data: g } = await db.from("site_alerts").select("*").eq("kind", "guardia").maybeSingle();
    roles = ["COORD_GENERAL", "COORD_ESCUELA", "PROFESOR", "MONITOR", "MEDICO", "GUARDAVIDAS", "ENCARGADO_MATERIAL"];
    msg = g?.active
      ? { title: "🛠 Horario de guardia", body: `${g.title ?? "Revisión general"} — Brisa queda en pausa un rato. Si tenés una urgencia, avisá a coordinación en persona.`, tag: "guardia", urgent: false }
      : { title: "✅ Brisa ya está disponible", body: "Terminó el horario de guardia. Ya podés volver a usar la app.", tag: "guardia", urgent: false };
  } else if (body.type === "test") {
    // Aviso de prueba desde Ajustes: solo a esa persona, con unos segundos para que alcance a cerrar la app
    if (typeof body.user !== "string") return new Response("Falta la persona", { status: 400 });
    onlyUser = body.user;
    await new Promise((r) => setTimeout(r, 8000));
    msg = { title: "✅ Avisos funcionando", body: "Este celular recibe los avisos de Brisa aunque la app esté cerrada.", tag: "prueba", urgent: false };
  } else {
    return new Response("Tipo desconocido", { status: 400 });
  }

  let q = db.from("push_subs").select("endpoint,p256dh,auth,user_id,role");
  if (onlyUser) q = q.eq("user_id", onlyUser);
  const { data: subs, error } = await q;
  if (error) return new Response(error.message, { status: 500 });

  // Se usa el rol ACTUAL de cada persona (el guardado en el celular puede haber quedado viejo)
  // y no se avisa a cuentas desactivadas
  const { data: profs } = await db.from("profiles").select("id,role,active");
  const prof = new Map((profs ?? []).map((p: { id: string; role: string; active: boolean }) => [p.id, p]));
  const targets = (subs ?? []).filter((s) => {
    const p = prof.get(s.user_id);
    if (p && p.active === false) return false;
    const role = p?.role ?? s.role;
    return !roles || roles.includes(role);
  });

  const payload = JSON.stringify(msg);
  const results = await Promise.allSettled(
    targets.map(async (s) => {
      try {
        await webpush.sendNotification(
          { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
          payload,
          { TTL: 3600, urgency: "high" },
        );
      } catch (e) {
        const code = (e as { statusCode?: number }).statusCode;
        // El celular dio de baja la suscripción: se borra para no reintentar
        if (code === 404 || code === 410) await db.from("push_subs").delete().eq("endpoint", s.endpoint);
        throw e;
      }
    }),
  );
  const sent = results.filter((r) => r.status === "fulfilled").length;
  return Response.json({ sent, failed: results.length - sent });
});
