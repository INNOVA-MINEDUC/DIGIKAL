-- ════════════════════════════════════════════════════════════════════════
-- Agrega el estado 'no_coincide' a solicitudes_cambio_serie
-- ════════════════════════════════════════════════════════════════════════
-- Antes, cuando el personal marcaba que la serie escrita NO coincide con el
-- documento, la solicitud se quedaba con estado = 'pendiente' (para poder
-- corregirla o rechazarla después). El problema: se veía IDÉNTICA a una
-- solicitud que nadie ha revisado todavía, tanto en la bandeja como al
-- consultar el estado públicamente.
--
-- Este script agrega 'no_coincide' como un estado propio del ENUM, para que
-- quede como un paso más del flujo (pendiente → no_coincide/verificada →
-- rechazada/aprobada), visible aparte en vez de simulado con otra columna.
--
-- Ejecutar UNA sola vez contra la base de producción de tablets. No toca el
-- estado de ninguna fila existente (todas siguen con el que ya tenían).
--
-- Estado al 13/11/2026: NO aplicado en producción. Hasta aplicarlo, el botón
-- "No coincide" de Verificar series falla allí: la base está en modo estricto
-- y rechaza guardar un valor que el ENUM no admite.
--
-- Por qué también cambia `activa`
-- -------------------------------
-- `activa` vale 1 mientras la solicitud está abierta, y el índice único
-- ux_sol_activa sólo admite UNA solicitud abierta por equipo. Antes contaba
-- como abiertas 'pendiente' y 'verificada'. Pero 'no_coincide' TAMBIÉN está
-- abierta: el backend permite volver a verificarla cuando llega el documento
-- corregido (ver SolicitudSerieController.verificarSolicitud). Si sólo se
-- agregara el valor al ENUM, una solicitud en 'no_coincide' dejaría de contar
-- como abierta y se podría crear otra para el mismo equipo, justo el caso que
-- el índice existe para impedir.
--
-- Antes de ejecutar: confirme que no hay dos solicitudes 'pendiente' o
-- 'verificada' sobre el mismo equipo (el índice ya lo impide, así que no
-- debería haberlas) y haga un respaldo de la tabla.
-- ════════════════════════════════════════════════════════════════════════

ALTER TABLE solicitudes_cambio_serie
  MODIFY COLUMN estado ENUM('pendiente','no_coincide','verificada','aprobada','rechazada')
  NOT NULL DEFAULT 'pendiente';

-- La columna generada forma parte del índice único: se quita el índice, se
-- redefine la columna y se vuelve a crear el índice.
ALTER TABLE solicitudes_cambio_serie DROP INDEX ux_sol_activa;

ALTER TABLE solicitudes_cambio_serie
  MODIFY COLUMN activa TINYINT GENERATED ALWAYS AS
    (CASE WHEN estado IN ('pendiente','no_coincide','verificada') THEN 1 ELSE NULL END) STORED;

ALTER TABLE solicitudes_cambio_serie
  ADD UNIQUE KEY ux_sol_activa (tipo_beneficiario, cod_persona, cod_estab_reportado, activa);
