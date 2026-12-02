-- ============================================================================
--  Ciudadanía Digikal — Solicitudes de cambio de número de serie
--  Base: la MISMA base del servicio de tablets (la que tiene `dispositivos`,
--        `dispositivos_docentes` y `establecimientos`).
--
--  Qué resuelve
--  ------------
--  Una OPF / dirección detecta que la serie registrada de una tableta no
--  coincide con la del equipo físico. Para corregirla envía una solicitud
--  adjuntando un documento FIRMADO Y SELLADO por el director que autoriza el
--  cambio. El documento se guarda en el bucket (COSMO) y aquí sólo queda su
--  URL. Al aprobarse, el backend actualiza la serie real en `dispositivos` o
--  `dispositivos_docentes`, y esta fila conserva la CONSTANCIA de cuál era la
--  serie anterior.
--
--  Por qué no hay FK hacia la tableta
--  ----------------------------------
--  La "tableta" vive en DOS tablas distintas con claves primarias compuestas
--  diferentes:
--      dispositivos          → PK (cod_pers, cod_estab_reportado)
--      dispositivos_docentes → PK (num_empleado, cod_estab_reportado)
--  Una FK sólo puede apuntar a una tabla, así que en su lugar se guardan las
--  coordenadas de la fila a corregir (`tipo_beneficiario` dice en qué tabla
--  buscar, `cod_persona` es la primera mitad de esa PK) y se indexan juntas.
--  La única FK real es hacia `establecimientos`, que sí es una tabla única con
--  PK simple.
--
--  Una solicitud es UN EQUIPO, no una columna
--  ------------------------------------------
--  En `dispositivos_docentes`, `serie` y `serie_2` son los dos IMEI del mismo
--  aparato de doble SIM: si el equipo se reemplaza, cambian los dos a la vez.
--  Por eso hay `serie_2_anterior` / `serie_2_nueva` en lugar de una columna
--  que diga cuál de las dos se corrige. En estudiantes ambas van en NULL.
--  `tipo_cambio` decide qué pasa con la serie vieja:
--      correccion    → era un error de tipeo; el equipo es el mismo.
--      garantia      → el proveedor cambió el equipo; la serie vieja fue real.
--      robo_extravio → como garantía, pero el equipo se perdió.
--
--  Historial de este archivo
--  -------------------------
--  13/11/2026: actualizado a la estructura REAL de producción. La versión
--  anterior era la del primer diseño (tenía `campo_serie` y le faltaban
--  tipo_cambio, serie_2_*, marca_nueva, modelo_nuevo, documento_garantia_url y
--  activa): una instalación nueva hecha con ella fallaba con el código actual.
--  Incluye además el estado 'no_coincide' y la columna `activa` corregida; en
--  una base que ya tiene la tabla, eso se aplica con
--  agregar_estado_no_coincide.sql.
--
--  Ejecutar UNA sola vez. No modifica ninguna tabla existente.
-- ============================================================================

CREATE TABLE IF NOT EXISTS `solicitudes_cambio_serie` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,

  -- ── Qué tableta se corrige (coordenadas de la fila, ver nota arriba) ──────
  `tipo_beneficiario`   ENUM('estudiante','docente') NOT NULL,
  -- dispositivos.cod_pers  |  dispositivos_docentes.num_empleado
  `cod_persona`         VARCHAR(20)  NOT NULL,
  `cod_estab_reportado` VARCHAR(20)  NOT NULL,
  `tipo_cambio`         ENUM('correccion','garantia','robo_extravio') NOT NULL,

  -- ── Constancia del cambio ────────────────────────────────────────────────
  -- Las series "anteriores" se copian al crear la solicitud y NO se vuelven a
  -- tocar: son la prueba de qué decía el registro antes.
  `serie_anterior`      VARCHAR(60)  NOT NULL,
  `serie_2_anterior`    VARCHAR(60)  DEFAULT NULL,   -- segundo IMEI (docentes)
  `serie_nueva`         VARCHAR(60)  NOT NULL,
  `serie_2_nueva`       VARCHAR(60)  DEFAULT NULL,
  -- Sólo si el reemplazo por garantía vino con otro equipo.
  `marca_nueva`         VARCHAR(60)  DEFAULT NULL,
  `modelo_nuevo`        VARCHAR(60)  DEFAULT NULL,
  -- Se marcan cuando el UPDATE sobre dispositivos/_docentes ya se ejecutó.
  `serie_aplicada`      TINYINT(1)   NOT NULL DEFAULT 0,
  `aplicada_en`         DATETIME     DEFAULT NULL,

  -- ── Documento firmado y sellado por el director ──────────────────────────
  -- URL pública del bucket (COSMO) o `local:<carpeta>/<archivo>` si el bucket
  -- no estaba disponible y se guardó en disco (ver services/bucketService.js).
  `documento_url`          VARCHAR(500) NOT NULL,
  `documento_nombre`       VARCHAR(255) DEFAULT NULL,   -- nombre original subido
  `documento_mime`         VARCHAR(100) DEFAULT NULL,
  `documento_tamano`       INT          DEFAULT NULL,   -- bytes
  -- Constancia del proveedor en los cambios por garantía.
  `documento_garantia_url` VARCHAR(500) DEFAULT NULL,

  -- ── Flujo de la solicitud ────────────────────────────────────────────────
  -- pendiente → no_coincide / verificada → aprobada / rechazada
  `estado`              ENUM('pendiente','no_coincide','verificada','aprobada','rechazada')
                        NOT NULL DEFAULT 'pendiente',
  `motivo`              VARCHAR(500) DEFAULT NULL,   -- por qué se pide el cambio
  `motivo_rechazo`      VARCHAR(500) DEFAULT NULL,

  -- ── Verificación: ¿la serie escrita coincide con la del documento? ───────
  `verificado_en`       DATETIME     DEFAULT NULL,
  `verificado_por`      VARCHAR(255) DEFAULT NULL,
  `verificacion_nota`   VARCHAR(500) DEFAULT NULL,

  -- ── Quién la envía (datos de contacto, no del beneficiario) ──────────────
  `solicitante_nombre`   VARCHAR(255) DEFAULT NULL,
  `solicitante_email`    VARCHAR(255) DEFAULT NULL,
  `solicitante_telefono` VARCHAR(30)  DEFAULT NULL,

  -- ── Quién la revisa (personal con sesión en DIGIKAL) ─────────────────────
  `revisado_por_id`     INT          DEFAULT NULL,
  `revisado_por_nombre` VARCHAR(255) DEFAULT NULL,
  `revisado_por_email`  VARCHAR(255) DEFAULT NULL,
  `revisado_en`         DATETIME     DEFAULT NULL,

  `creado_en`      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `actualizado_en` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
                            ON UPDATE CURRENT_TIMESTAMP,

  -- 1 mientras la solicitud está abierta, NULL al cerrarse. Con el índice
  -- único ux_sol_activa deja UNA sola solicitud abierta por equipo (los NULL
  -- no chocan entre sí, así que las cerradas no estorban). 'no_coincide'
  -- cuenta como abierta: se puede volver a verificar.
  `activa` TINYINT GENERATED ALWAYS AS
    (CASE WHEN `estado` IN ('pendiente','no_coincide','verificada') THEN 1 ELSE NULL END) STORED,

  PRIMARY KEY (`id`),

  UNIQUE KEY `ux_sol_activa` (`tipo_beneficiario`, `cod_persona`, `cod_estab_reportado`, `activa`),
  -- Localizar rápido la fila de dispositivo a actualizar al aprobar.
  KEY `ix_sol_dispositivo` (`tipo_beneficiario`, `cod_persona`, `cod_estab_reportado`),
  -- Buscar solicitudes por cualquiera de las series (antes / después).
  KEY `ix_sol_serie_anterior`   (`serie_anterior`),
  KEY `ix_sol_serie_2_anterior` (`serie_2_anterior`),
  KEY `ix_sol_serie_nueva`      (`serie_nueva`),
  KEY `ix_sol_tipo_estado` (`tipo_cambio`, `estado`),
  -- Bandeja de revisión: "las pendientes, más nuevas primero".
  KEY `ix_sol_estado` (`estado`, `creado_en`),
  KEY `ix_sol_estab`  (`cod_estab_reportado`),

  CONSTRAINT `fk_sol_estab`
    FOREIGN KEY (`cod_estab_reportado`) REFERENCES `establecimientos` (`codigo`)
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
