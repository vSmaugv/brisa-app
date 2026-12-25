# Brisa · Gestión de verano

App web para el personal de la escuela de verano: alertas, materiales, asistencia, cronogramas y equipo.

## Archivos
- `index.html`: la app completa.
- `manifest.webmanifest`, `sw.js` e íconos: permiten instalarla como app y abrirla sin conexión.
- `supabase/`: scripts para correr una vez en el SQL Editor de Supabase.
  - `cronogramas.sql`: carga los cronogramas de cada grupo.
  - `eliminar-usuarios.sql`: habilita eliminar cuentas (la de Genadev queda protegida).
  - `ayudas-seguras.sql`: evita que dos personas que tocan "Tomar" a la vez dejen la alerta como resuelta.
  - `momentos.sql`: función Momentos para coordinación (requiere volver a desplegar send-push para la notificación).
  - `guardias-agregar.sql`: suma a Agustín (martes), Morena (miércoles) y Paco (viernes) a la guardia de todos los cronogramas.
  - `cronogramas-nuevos.sql`: cronogramas rehechos para todos los grupos (merienda común 10:45–11:15, sin cruces de actividades salvo pileta). Guarda respaldo en cronogramas_respaldo.
  - `borrar-grupo-10-11.sql`: borra el cronograma viejo del Grupo 10 y 11 años (antes se asegura de que existan los de 10 años y 11 años).
  - `ubicaciones.sql`: pestaña ¿Dónde estamos? (en qué lugar del club está cada grupo).
  - `cronograma-11.sql`: carga el cronograma propio del Grupo 11 años (sin choques de horario con otros grupos, salvo la pileta).
  - `grupos-10-11.sql`: crea los cronogramas separados de Grupo 10 años y Grupo 11 años (copia del de Pablo).
  - `llamar-doctora.sql`: botón del Laboratorio DEV para llamar a la doctora con un mensaje largo (requiere llamar-profes.sql y volver a desplegar send-push).
  - `llamar-profes.sql`: botón del Laboratorio DEV para hacer sonar el teléfono de los profes (requiere push.sql y volver a desplegar send-push).
  - `prestamos-proteccion.sql`: las salidas de material quedan como registro permanente (no se pueden alterar ni reabrir).

## Falta subir
- `supabase.js` (librería de Supabase, v2.75.1)
- `emergenciainicio.mp3` y `emergencialarga.mp3` (sonidos del protocolo)
- `supabase/asistencia-borrar.sql` — permite borrar una marca de asistencia (botón ✕ en Asistencia).
- `supabase/asistencia-profes.sql` — profes y monitores manejan toda la asistencia (también días anteriores) y los alumnos.
- `supabase/pedidos-material.sql` — botón «Pedir material»: les suena a los encargados de material y queda anotado en «Pedidos de material» (después, volver a desplegar `send-push`).
- `supabase/avisos-estado.sql` — avisos con la app cerrada: renovación automática, «Probar aviso» y «Avisos del equipo» (después, volver a desplegar `send-push`).
- `supabase/cronograma-345-pileta-merienda.sql` — Grupo 3, 4 y 5: primero pileta (10:45–11:30) y después merienda (11:30–12:00).
- `supabase/cronograma-345-pileta-merienda-v2.sql` — versión 2 (más flexible con el nombre): SOLO Grupo 3, 4 y 5, primero pileta y después merienda.
- `supabase/cronogramas-volver-y-345.sql` — vuelve todos los cronogramas a como estaban y deja SOLO al Grupo 3, 4 y 5 con merienda a las 10:00 (reemplaza a los dos SQL de pileta/merienda del 21/12).
