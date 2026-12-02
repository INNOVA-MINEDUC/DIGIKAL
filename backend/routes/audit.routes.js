import express from 'express';
import { getAuditLogs, exportAuditLogs, logDownload } from '../controllers/AuditController.js';
import { requireAdmin, requireRoles } from '../middlewares/auth.middleware.js';
import { apiLimiter, escrituraLimiter } from '../middlewares/rateLimit.middleware.js';
import { ROLES_DOTACION } from '../config/env.js';

const router = express.Router();

// La sesión ya la exige la barrera de app.js; el rol se comprueba aquí.

// 📜 Leer la bitácora: sólo administrador. Contiene la actividad de todos los
// usuarios, así que no la abre ni al rol `auditor`.
router.get('/', apiLimiter, requireAdmin, getAuditLogs);

// 📄 Exportar la bitácora completa (con los filtros aplicados) para el PDF.
// Mismo permiso que leerla. La descarga queda registrada en el servidor antes
// de entregar los datos, así que no depende de que el navegador la avise.
router.get('/exportar', apiLimiter, requireAdmin, exportAuditLogs);

// ⬇️ Registrar una descarga de reporte: lo dispara la vista "Dotaciones", así
// que lo pueden usar los mismos roles que acceden a ella.
router.post('/log-download', escrituraLimiter, requireRoles(...ROLES_DOTACION), logDownload);

export default router;
