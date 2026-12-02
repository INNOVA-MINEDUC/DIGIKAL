import { Op } from "sequelize";
import AuditLog from "../models/AuditLog.js";
import { logAction } from "../services/auditService.js";
import { errorServidor, errorValidacion } from '../utils/http.js';
import logger from '../utils/logger.js';

/* ── Filtros de la bitácora ────────────────────────────────────────────────
   Una sola definición para la tabla y para la exportación, de modo que el PDF
   contenga exactamente lo que el administrador está viendo.

   Las fechas llegan como "AAAA-MM-DD" (input type=date) y son días completos
   en hora de Guatemala. Antes se hacía `new Date("2026-11-12")`, que es la
   medianoche UTC: "Hasta el 12" dejaba fuera TODO el día 12, y "Desde el 12"
   arrastraba las últimas seis horas del 11. Guatemala está en UTC-6 todo el
   año (no aplica horario de verano), así que el desfase es fijo. */
const ZONA_GT = "-06:00";
const FECHA = /^\d{4}-\d{2}-\d{2}$/;

/* Más reciente primero. `createdAt` se guarda sin fracciones de segundo, así
   que dos acciones del mismo segundo (un inicio de sesión y la exportación que
   le sigue) empataban y salían en orden arbitrario; el id las desempata. */
const ORDEN_BITACORA = [["createdAt", "DESC"], ["id", "DESC"]];

class FiltroInvalido extends Error {}

const construirFiltro = ({ userId, action, module, startDate, endDate }) => {
  const where = {};

  if (userId) where.userId = userId;
  if (action) where.action = action;
  if (module) where.module = module;

  for (const [nombre, valor] of [["Desde", startDate], ["Hasta", endDate]]) {
    if (valor && !FECHA.test(valor)) throw new FiltroInvalido(`La fecha "${nombre}" no es válida.`);
  }
  if (startDate && endDate && startDate > endDate) {
    throw new FiltroInvalido('La fecha "Desde" no puede ser posterior a "Hasta".');
  }

  if (startDate || endDate) {
    where.createdAt = {};
    if (startDate) where.createdAt[Op.gte] = new Date(`${startDate}T00:00:00.000${ZONA_GT}`);
    if (endDate) where.createdAt[Op.lte] = new Date(`${endDate}T23:59:59.999${ZONA_GT}`);
  }

  return where;
};

export const getAuditLogs = async (req, res) => {
  try {
    const { page = 1, limit = 20 } = req.query;

    let where;
    try {
      where = construirFiltro(req.query);
    } catch (error) {
      if (error instanceof FiltroInvalido) return errorValidacion(res, error.message);
      throw error;
    }

    const pageNum = Math.max(parseInt(page, 10) || 1, 1);
    const limitNum = Math.max(parseInt(limit, 10) || 20, 1);

    const { count, rows } = await AuditLog.findAndCountAll({
      where,
      order: ORDEN_BITACORA,
      limit: limitNum,
      offset: (pageNum - 1) * limitNum,
    });

    res.json({
      data: rows,
      total: count,
      page: pageNum,
      totalPages: Math.ceil(count / limitNum),
    });
  } catch (error) {
    logger.error(error);
    res.status(500).json({ message: "Error al obtener la bitácora de auditoría" });
  }
};

/* ── Exportación completa de la bitácora ───────────────────────────────────
   Devuelve TODOS los registros que cumplen los filtros (sin paginar) para que
   el navegador arme el PDF.

   La descarga se registra aquí, en el servidor, y ANTES de entregar los datos:
   no depende de que el navegador avise después, como en el reporte de
   dotaciones. Si el registro no se puede escribir, no se entrega nada: una
   copia de la bitácora no puede salir sin dejar constancia de quién la sacó.

   El tope evita que una exportación sin filtros arme un JSON y un PDF que el
   navegador no pueda manejar; por encima de él se pide acotar por fechas. */
const MAX_EXPORTACION = 20000;

const describirFiltrosBitacora = ({ startDate, endDate, module, action }) => {
  const partes = [];
  if (startDate || endDate) partes.push(`del ${startDate || "inicio"} al ${endDate || "día de hoy"}`);
  if (module) partes.push(`módulo ${module}`);
  if (action) partes.push(`acción ${action}`);
  return partes.length ? partes.join(", ") : "sin filtros";
};

export const exportAuditLogs = async (req, res) => {
  try {
    let where;
    try {
      where = construirFiltro(req.query);
    } catch (error) {
      if (error instanceof FiltroInvalido) return errorValidacion(res, error.message);
      throw error;
    }

    const total = await AuditLog.count({ where });
    if (total === 0) return errorValidacion(res, "No hay registros para exportar con esos filtros.", 404);
    if (total > MAX_EXPORTACION) {
      return errorValidacion(
        res,
        `Hay ${total.toLocaleString("es-GT")} registros y el máximo por exportación es ` +
        `${MAX_EXPORTACION.toLocaleString("es-GT")}. Acote el rango con "Desde" y "Hasta".`,
        422
      );
    }

    const filtros = describirFiltrosBitacora(req.query);

    // Primero se registra la descarga; si falla, el catch responde 500 y no
    // sale ningún dato.
    await logAction(req, {
      action: "DATA_DOWNLOAD",
      module: "AUDITORIA",
      // "previos": el PDF trae además este mismo registro si entra en el filtro.
      description: `Exportó la bitácora de auditoría en PDF (${total} registro(s) previos a esta exportación; ${filtros})`,
      estricto: true,
    });

    // Se leen después de registrar: si la descarga entra en el filtro, el PDF
    // la incluye, y el documento lleva su propia constancia.
    const data = await AuditLog.findAll({
      where,
      attributes: ["id", "createdAt", "userName", "userEmail", "action", "module", "description", "status"],
      order: ORDEN_BITACORA,
      limit: MAX_EXPORTACION + 1,
    });

    return res.json({
      data,
      total: data.length,
      filtros,
      generadoEn: new Date().toISOString(),
      generadoPor: { nombre: req.user.name, correo: req.user.email },
    });
  } catch (error) {
    return errorServidor(res, "[Auditoría] exportAuditLogs", error, "No se pudo exportar la bitácora de auditoría");
  }
};

// Traduce el objeto de filtros del front a una frase legible para la bitácora.
const describirFiltros = (filtros) => {
  if (!filtros || typeof filtros !== "object") return "sin filtros";

  const partes = [];
  if (filtros.departamento) partes.push(`departamento ${filtros.departamento}`);
  if (filtros.municipio) partes.push(`municipio ${filtros.municipio}`);
  if (filtros.origen) partes.push(`origen ${filtros.origen}`);
  // Reporte de establecimientos dotados y conectados.
  if (filtros.estado) partes.push(`estado ${filtros.estado}`);
  if (filtros.proveedor) partes.push(`proveedor ${filtros.proveedor}`);
  if (filtros.tipoConectividad) partes.push(`conectividad ${filtros.tipoConectividad}`);
  if (filtros.conexionDesde || filtros.conexionHasta) {
    partes.push(`conexión del ${filtros.conexionDesde || "inicio"} al ${filtros.conexionHasta || "día de hoy"}`);
  }
  if (filtros.dotacionDesde || filtros.dotacionHasta) {
    partes.push(`dotación del ${filtros.dotacionDesde || "inicio"} al ${filtros.dotacionHasta || "día de hoy"}`);
  }

  return partes.length ? partes.join(", ") : "sin filtros";
};

// Reportes que se pueden descargar, para nombrarlos en la bitácora. Sin
// `reporte` (o con uno desconocido) se asume el de dotaciones, el original.
const REPORTES = {
  dotaciones: "dotaciones",
  establecimientos: "establecimientos dotados y conectados",
};

export const logDownload = async (req, res) => {
  try {
    const { format, filtros, reporte } = req.body;

    const formato = String(format || "").toUpperCase() || "DESCONOCIDO";
    // hasOwn: `reporte` lo manda el cliente, y con "constructor" la búsqueda
    // directa devolvería lo heredado de Object.
    const nombreReporte = Object.hasOwn(REPORTES, reporte ?? "") ? REPORTES[reporte] : REPORTES.dotaciones;

    await logAction(req, {
      action: "DATA_DOWNLOAD",
      module: "REPORTES",
      description: `Descargó el reporte de ${nombreReporte} en ${formato} (${describirFiltros(filtros)})`,
    });

    res.status(201).json({ message: "Descarga registrada" });
  } catch (error) {
    logger.error(error);
    res.status(500).json({ message: "Error al registrar la descarga" });
  }
};
