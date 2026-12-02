-- ============================================================================
--  DIGIKAL — Esquema de la base de datos (estructura)
-- ============================================================================
--
--  Qué contiene
--  ------------
--  La estructura completa de las 18 tablas de la base de DIGIKAL: columnas,
--  tipos, claves primarias, índices y claves foráneas. NO contiene datos.
--
--  De dónde sale
--  -------------
--  Del esquema REAL (SHOW CREATE TABLE) de una base con las 9 migraciones del
--  repositorio aplicadas, normalizado para que se ejecute igual en MySQL 8 y
--  en MariaDB 10.5 o superior:
--    · colación utf8mb4_unicode_ci (utf8mb4_uca1400_ai_ci sólo existe en
--      MariaDB 11+ y MySQL 8 la rechaza);
--    · nombres de tabla con su capitalización real (Users, SequelizeMeta):
--      en el servidor Linux las mayúsculas importan;
--    · claves foráneas con nombre único fk_<tabla>_<columna>.
--
--  Cómo usarlo
--  -----------
--  1. Crear la base vacía y seleccionarla:
--         CREATE DATABASE innova_spa CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
--         USE innova_spa;
--  2. Ejecutar este archivo:
--         mysql -u <usuario> -p innova_spa < backend/sql/digikal_esquema.sql
--  3. Cargar los catálogos (roles, departamentos, municipios...) con los seeders:
--         cd backend && npx sequelize-cli db:seed:all
--
--  Por qué SequelizeMeta trae filas y SequelizeData no
--  ---------------------------------------------------
--  · SequelizeMeta se llena con las 9 migraciones: la estructura ya está
--    creada, y sin esas filas `db:migrate` intentaría crearla otra vez.
--  · SequelizeData queda vacía a propósito: así `db:seed:all` carga los
--    catálogos, que son necesarios para operar (sin roles no se puede crear
--    ningún usuario).
--
--  Seguridad del script
--  --------------------
--  Usa CREATE TABLE IF NOT EXISTS: sobre una base que ya tiene las tablas no
--  modifica ni borra nada. No sirve para ACTUALIZAR una base existente; para
--  eso están las migraciones (ver backend/docs/GUIA_MIGRACIONES.md).
--
--  Base de tabletas (Ciudadanía Digikal)
--  -------------------------------------
--  Es una base EXTERNA, de otro sistema, y no se incluye aquí. Los scripts de
--  la tabla que sí es de este proyecto están en esta misma carpeta:
--    · solicitudes_cambio_serie.sql    → creación de la tabla
--    · agregar_estado_no_coincide.sql  → parche del estado 'no_coincide'
--    · tablets_pruebas_local.sql       → réplica local para pruebas
--
--  Mantenimiento: si se agrega una migración, este archivo queda desactualizado
--  hasta regenerarlo desde una base migrada.
-- ============================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;


-- ----------------------------------------------------------------------------
-- 1. roles
--    Catálogo de roles: 1 administrador, 2 usuario general, 3 auditor interno.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `roles` (
  `id` int NOT NULL AUTO_INCREMENT,
  `nombre` varchar(255) NOT NULL,
  `descripcion` varchar(255) NOT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `nombre` (`nombre`),
  UNIQUE KEY `descripcion` (`descripcion`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 2. Users
--    Cuentas de acceso. tokenVersion invalida las sesiones; failedLoginAttempts y lockedUntil bloquean la cuenta ante intentos fallidos.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `Users` (
  `id` int NOT NULL AUTO_INCREMENT,
  `name` varchar(255) NOT NULL,
  `email` varchar(255) NOT NULL,
  `password` varchar(255) NOT NULL,
  `roleId` int DEFAULT NULL,
  `active` tinyint(1) NOT NULL DEFAULT 1,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  `tokenVersion` int NOT NULL DEFAULT 0,
  `failedLoginAttempts` int NOT NULL DEFAULT 0,
  `lockedUntil` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `email` (`email`),
  KEY `roleId` (`roleId`),
  CONSTRAINT `fk_users_roleId` FOREIGN KEY (`roleId`) REFERENCES `roles` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 3. departamentos
--    Catálogo geográfico: departamentos.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `departamentos` (
  `id` int NOT NULL AUTO_INCREMENT,
  `nombre` varchar(255) NOT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 4. municipios
--    Catálogo geográfico: municipios de cada departamento.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `municipios` (
  `id` int NOT NULL AUTO_INCREMENT,
  `nombre` varchar(255) NOT NULL,
  `departamentoId` int NOT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  KEY `departamentoId` (`departamentoId`),
  CONSTRAINT `fk_municipios_departamentoId` FOREIGN KEY (`departamentoId`) REFERENCES `departamentos` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 5. escuelas
--    Establecimientos educativos con su código, contacto y ubicación.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `escuelas` (
  `id` int NOT NULL AUTO_INCREMENT,
  `nombreEscuela` varchar(255) NOT NULL,
  `codigoEscuela` varchar(255) NOT NULL,
  `departamentoId` int DEFAULT NULL,
  `municipioId` int DEFAULT NULL,
  `direccion` varchar(255) DEFAULT NULL,
  `telefono` varchar(255) DEFAULT NULL,
  `correo` varchar(255) DEFAULT NULL,
  `director` varchar(255) DEFAULT NULL,
  `nivel` varchar(255) DEFAULT NULL,
  `jornada` varchar(255) DEFAULT NULL,
  `cantidadEquipoEntregado` int DEFAULT 0,
  `cantidadEstudiantesBeneficiados` int DEFAULT 0,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `codigoEscuela` (`codigoEscuela`),
  KEY `departamentoId` (`departamentoId`),
  KEY `municipioId` (`municipioId`),
  CONSTRAINT `fk_escuelas_departamentoId` FOREIGN KEY (`departamentoId`) REFERENCES `departamentos` (`id`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_escuelas_municipioId` FOREIGN KEY (`municipioId`) REFERENCES `municipios` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 6. internet
--    Conexión a internet entregada junto con una dotación.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `internet` (
  `id` int NOT NULL AUTO_INCREMENT,
  `empresa` varchar(255) DEFAULT NULL,
  `fecha_instalacion` date DEFAULT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 7. dotaciones
--    Entregas de equipamiento a un establecimiento, con su origen (donación o compra).
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `dotaciones` (
  `id` int NOT NULL AUTO_INCREMENT,
  `id_escuela` int NOT NULL,
  `id_internet` int DEFAULT NULL,
  `fecha_entrega` datetime DEFAULT NULL,
  `descripcion` varchar(255) DEFAULT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  `origen` enum('DONACION','COMPRA') NOT NULL DEFAULT 'DONACION',
  PRIMARY KEY (`id`),
  KEY `id_escuela` (`id_escuela`),
  KEY `id_internet` (`id_internet`),
  CONSTRAINT `fk_dotaciones_id_escuela` FOREIGN KEY (`id_escuela`) REFERENCES `escuelas` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_dotaciones_id_internet` FOREIGN KEY (`id_internet`) REFERENCES `internet` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 8. actas
--    Actas firmadas que respaldan una dotación. Una dotación admite varias.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `actas` (
  `id` int NOT NULL AUTO_INCREMENT,
  `no_acta` varchar(255) DEFAULT NULL,
  `dotacion_id` int NOT NULL,
  `fecha_entrega` date DEFAULT NULL,
  `folios` varchar(255) DEFAULT NULL,
  `correlativo` varchar(255) DEFAULT NULL,
  `acta_pdf` varchar(255) DEFAULT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  `origen` enum('DONACION','COMPRA') NOT NULL DEFAULT 'DONACION',
  PRIMARY KEY (`id`),
  KEY `actas_dotacion_id_fk` (`dotacion_id`),
  CONSTRAINT `actas_dotacion_id_fk` FOREIGN KEY (`dotacion_id`) REFERENCES `dotaciones` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 9. dotacion_imagenes
--    Fotografías de evidencia de una dotación.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `dotacion_imagenes` (
  `id` int NOT NULL AUTO_INCREMENT,
  `dotacion_id` int NOT NULL,
  `url` varchar(255) NOT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  KEY `dotacion_id` (`dotacion_id`),
  CONSTRAINT `fk_dotacion_imagenes_dotacion_id` FOREIGN KEY (`dotacion_id`) REFERENCES `dotaciones` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 10. tipo_equipos
--    Catálogo de tipos de equipo.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `tipo_equipos` (
  `id` int NOT NULL AUTO_INCREMENT,
  `nombre` varchar(255) NOT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `nombre` (`nombre`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 11. modelo_equipos
--    Catálogo de modelos de cada tipo de equipo.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `modelo_equipos` (
  `id` int NOT NULL AUTO_INCREMENT,
  `tipo_id` int NOT NULL,
  `nombre_modelo` varchar(255) NOT NULL,
  `descripcion_tecnica` text DEFAULT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  KEY `tipo_id` (`tipo_id`),
  CONSTRAINT `fk_modelo_equipos_tipo_id` FOREIGN KEY (`tipo_id`) REFERENCES `tipo_equipos` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 12. equipos
--    Inventario físico: número de serie, código SICOIN y valor.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `equipos` (
  `id` int NOT NULL AUTO_INCREMENT,
  `modelo_id` int NOT NULL,
  `numero_serie` varchar(255) NOT NULL,
  `codigo_sicoin` varchar(255) NOT NULL,
  `valor` int DEFAULT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `numero_serie` (`numero_serie`),
  UNIQUE KEY `codigo_sicoin` (`codigo_sicoin`),
  KEY `modelo_id` (`modelo_id`),
  CONSTRAINT `fk_equipos_modelo_id` FOREIGN KEY (`modelo_id`) REFERENCES `modelo_equipos` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 13. dotaciones_equipos
--    Relación entre dotaciones y equipos entregados.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `dotaciones_equipos` (
  `id` int NOT NULL AUTO_INCREMENT,
  `dotacion_id` int NOT NULL,
  `equipo_id` int NOT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  KEY `dotacion_id` (`dotacion_id`),
  KEY `equipo_id` (`equipo_id`),
  CONSTRAINT `fk_dotaciones_equipos_dotacion_id` FOREIGN KEY (`dotacion_id`) REFERENCES `dotaciones` (`id`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_dotaciones_equipos_equipo_id` FOREIGN KEY (`equipo_id`) REFERENCES `equipos` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 14. beneficiarios
--    Población beneficiada por establecimiento y ciclo educativo.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `beneficiarios` (
  `id` int NOT NULL AUTO_INCREMENT,
  `escuela_id` int NOT NULL,
  `ciclo_educativo` varchar(255) DEFAULT NULL,
  `hombres` int NOT NULL DEFAULT 0,
  `mujeres` int NOT NULL DEFAULT 0,
  `docentes` int NOT NULL DEFAULT 0,
  `mayas` int NOT NULL DEFAULT 0,
  `xincas` int NOT NULL DEFAULT 0,
  `garifunas` int NOT NULL DEFAULT 0,
  `otros` int NOT NULL DEFAULT 0,
  `edad_0_13` int NOT NULL DEFAULT 0,
  `edad_13_30` int NOT NULL DEFAULT 0,
  `edad_30_60` int NOT NULL DEFAULT 0,
  `edad_mas_60` int NOT NULL DEFAULT 0,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  KEY `escuela_id` (`escuela_id`),
  CONSTRAINT `fk_beneficiarios_escuela_id` FOREIGN KEY (`escuela_id`) REFERENCES `escuelas` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 15. audit_logs
--    Bitácora de auditoría. No guarda la IP (migración drop-audit-ip).
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `audit_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `userId` int DEFAULT NULL,
  `userName` varchar(255) DEFAULT NULL,
  `userEmail` varchar(255) DEFAULT NULL,
  `action` varchar(255) NOT NULL,
  `module` varchar(255) NOT NULL,
  `resourceId` varchar(255) DEFAULT NULL,
  `description` varchar(255) NOT NULL,
  `status` varchar(255) NOT NULL DEFAULT 'SUCCESS',
  `userAgent` varchar(255) DEFAULT NULL,
  `createdAt` datetime NOT NULL,
  PRIMARY KEY (`id`),
  KEY `userId` (`userId`),
  CONSTRAINT `fk_audit_logs_userId` FOREIGN KEY (`userId`) REFERENCES `Users` (`id`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 16. tablets_ciudadania
--    Registro de tabletas de Ciudadanía Digital. numeroSerieNorm (columna generada) impide series repetidas sin importar mayúsculas ni espacios.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `tablets_ciudadania` (
  `id` int NOT NULL AUTO_INCREMENT,
  `numeroSerie` varchar(255) NOT NULL,
  `codigoEstablecimiento` varchar(255) NOT NULL,
  `nombreEstablecimiento` varchar(255) NOT NULL,
  `departamento` varchar(255) NOT NULL,
  `municipio` varchar(255) DEFAULT NULL,
  `observaciones` varchar(500) DEFAULT NULL,
  `registradoPorId` int DEFAULT NULL,
  `registradoPorNombre` varchar(255) DEFAULT NULL,
  `registradoPorEmail` varchar(255) DEFAULT NULL,
  `createdAt` datetime NOT NULL,
  `updatedAt` datetime NOT NULL,
  `numeroSerieNorm` varchar(255) GENERATED ALWAYS AS (LOWER(trim(`numeroSerie`))) STORED,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_tablets_ciudadania_serie` (`numeroSerieNorm`),
  KEY `idx_tablets_ciudadania_departamento` (`departamento`),
  KEY `idx_tablets_ciudadania_codigo_establecimiento` (`codigoEstablecimiento`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 17. SequelizeMeta
--    Control de Sequelize: migraciones ya aplicadas.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `SequelizeMeta` (
  `name` varchar(255) NOT NULL,
  PRIMARY KEY (`name`),
  UNIQUE KEY `name` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 18. SequelizeData
--    Control de Sequelize: seeders ya ejecutados.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `SequelizeData` (
  `name` varchar(255) NOT NULL,
  PRIMARY KEY (`name`),
  UNIQUE KEY `name` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


-- ----------------------------------------------------------------------------
-- Migraciones que esta estructura ya incluye
-- ----------------------------------------------------------------------------
INSERT IGNORE INTO `SequelizeMeta` (`name`) VALUES
  ('20260512224700-initial-schema.js'),
  ('20260617101831-create-audit-logs.js'),
  ('20260721120000-dotaciones-origen.js'),
  ('20260721140000-actas-multiples.js'),
  ('20260721160000-actas-origen.js'),
  ('20260812120000-user-security-fields.js'),
  ('20260818120000-drop-audit-ip.js'),
  ('20260818140000-municipios-faltantes.js'),
  ('20260819100000-create-tablets-ciudadania.js');


SET FOREIGN_KEY_CHECKS = 1;
