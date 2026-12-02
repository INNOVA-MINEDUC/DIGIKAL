import AuditLog from "../models/AuditLog.js";
import logger from '../utils/logger.js';

/**
 * Registra una acción en la bitácora.
 *
 * Por defecto un fallo al escribir sólo se anota en el log del servidor, para
 * que la bitácora nunca tumbe la operación que se está auditando. Con
 * `estricto: true` el error se relanza: es para las acciones que NO deben
 * ocurrir si no quedan registradas, como entregar una copia de la propia
 * bitácora (ver AuditController.exportAuditLogs).
 */
export async function logAction(req, { action, module, resourceId = null, description, status = 'SUCCESS', userOverride = null, estricto = false }) {
  try {
    const actor = userOverride || req.user || {};

    await AuditLog.create({
      userId: actor.id ?? null,
      userName: actor.name ?? null,
      userEmail: actor.email ?? null,
      action,
      module,
      resourceId: resourceId !== null ? String(resourceId) : null,
      description,
      status,
      // Sin `ipAddress`: es un dato personal y la trazabilidad la dan userId,
      // userName y userEmail. Ver la migración drop-audit-ip.
      userAgent: req.get('User-Agent') || null,
    });
  } catch (error) {
    logger.error('Error registrando auditoría:', error);
    if (estricto) throw error;
  }
}
