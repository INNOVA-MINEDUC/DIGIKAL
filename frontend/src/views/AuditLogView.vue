<template>
  <v-container class="py-10" fluid>
    <!-- Cabecera -->
    <v-card class="mb-6 px-4 py-2" elevation="2" border>
      <v-row align="center">
        <v-col cols="12" md="6">
          <div class="d-flex align-center">
            <v-icon size="40" color="indigo-darken-4" class="mr-3">mdi-clipboard-text-clock</v-icon>
            <div>
              <h1 class="text-h5 font-weight-bold text-indigo-darken-4 mb-0">
                BITÁCORA DE AUDITORÍA
              </h1>
              <span class="text-caption text-uppercase text-grey-darken-1">
                Gobierno de Guatemala | Registro de Actividad del Sistema
              </span>
            </div>
          </div>
        </v-col>
        <!-- Exporta TODOS los registros de los filtros aplicados (no sólo la
             página visible). La descarga queda registrada en la propia
             bitácora con el nombre y el correo de quien la hizo. -->
        <v-col cols="12" md="6" class="d-flex justify-md-end">
          <v-btn
            color="#b91c1c"
            variant="flat"
            prepend-icon="mdi-file-pdf-box"
            :loading="exportando"
            :disabled="total === 0"
            @click="exportarPdf"
          >
            Exportar PDF
          </v-btn>
        </v-col>
      </v-row>
    </v-card>

    <!-- Filtros -->
    <v-card class="mb-6 px-4 py-4" elevation="1" border>
      <v-row dense>
        <v-col cols="12" md="2">
          <v-text-field
            v-model="filters.startDate"
            label="Desde"
            type="date"
            variant="filled"
            density="compact"
            hide-details
          />
        </v-col>
        <v-col cols="12" md="2">
          <v-text-field
            v-model="filters.endDate"
            label="Hasta"
            type="date"
            variant="filled"
            density="compact"
            hide-details
          />
        </v-col>
        <v-col cols="12" md="3">
          <v-select
            v-model="filters.module"
            :items="modules"
            label="Módulo"
            variant="filled"
            density="compact"
            clearable
            hide-details
          />
        </v-col>
        <v-col cols="12" md="3">
          <v-select
            v-model="filters.action"
            :items="actions"
            label="Acción"
            variant="filled"
            density="compact"
            clearable
            hide-details
          />
        </v-col>
        <v-col cols="12" md="2" class="d-flex align-center">
          <v-btn color="indigo-darken-4" block @click="applyFilters">
            Filtrar
          </v-btn>
        </v-col>
      </v-row>
    </v-card>

    <!-- Tabla -->
    <v-card elevation="1" border class="table-size">
      <v-table hover class="admin-table">
        <thead>
          <tr class="bg-indigo-darken-4">
            <th class="text-white font-weight-bold">Fecha/Hora</th>
            <th class="text-white font-weight-bold">Usuario</th>
            <th class="text-white font-weight-bold">Acción</th>
            <th class="text-white font-weight-bold">Módulo</th>
            <th class="text-white font-weight-bold">Descripción</th>
            <th class="text-white font-weight-bold text-center">Estado</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="log in logs" :key="log.id">
            <td>{{ formatDate(log.createdAt) }}</td>
            <td class="font-weight-medium">{{ log.userName || log.userEmail || 'Desconocido' }}</td>
            <td>{{ log.action }}</td>
            <td>{{ log.module }}</td>
            <td class="text-truncate" style="max-width: 320px">{{ log.description }}</td>
            <td class="text-center">
              <v-chip
                :color="log.status === 'SUCCESS' ? 'success' : 'error'"
                size="small"
                label
                class="font-weight-bold"
              >
                {{ log.status === 'SUCCESS' ? 'OK' : 'ERROR' }}
              </v-chip>
            </td>
          </tr>
          <tr v-if="logs.length === 0">
            <!-- 6 columnas desde que se quitó la de IP -->
            <td colspan="6" class="text-center py-4 text-grey">No se encontraron registros.</td>
          </tr>
        </tbody>
      </v-table>

      <div class="d-flex flex-wrap align-center justify-space-between px-4 py-4 ga-2">
        <span class="text-caption text-grey-darken-1">
          {{ total }} registro(s) · página {{ page }} de {{ totalPages }}
        </span>
        <v-pagination
          v-model="page"
          :length="totalPages"
          :total-visible="7"
          @update:model-value="getLogs"
          density="comfortable"
        />
      </div>
    </v-card>
  </v-container>
</template>

<script setup>
import { ref, reactive, onMounted } from 'vue';
import Swal from 'sweetalert2'
import { jsPDF } from 'jspdf'
import autoTable from 'jspdf-autotable'
import api from '@/helpers/api.js'

const API_URL = "/api/v1/audit"

const logs = ref([]);
const page = ref(1);
const totalPages = ref(1);
const total = ref(0);
const PER_PAGE = 10;
const exportando = ref(false);

// AUDITORIA: las exportaciones de esta misma bitácora a PDF.
const modules = ['AUTH', 'USERS', 'EQUIPOS', 'DOTACIONES', 'UPLOAD', 'PROYECTOS', 'REPORTES', 'CIUDADANIA_SERIE', 'AUDITORIA'];
const actions = [
  'LOGIN_SUCCESS', 'LOGIN_FAILED',
  'USER_CREATED', 'USER_UPDATED', 'USER_DELETED',
  'EQUIPO_CREATED', 'EQUIPO_CATEGORIA_CREATED',
  'DOTACION_CREATED', 'EXCEL_BULK_UPLOAD',
  'PROYECTO_CREATED', 'DATA_DOWNLOAD',
  'SOLICITUD_SERIE_VERIFICADA', 'SOLICITUD_SERIE_NO_COINCIDE',
  'SOLICITUD_SERIE_APROBADA', 'SOLICITUD_SERIE_RECHAZADA',
];

const filters = reactive({
  startDate: '',
  endDate: '',
  module: null,
  action: null,
});

/* Filtros que se aplicaron con el botón Filtrar. La tabla, la paginación y el
   PDF usan estos y no lo que esté escrito en los campos: si alguien cambia una
   fecha sin pulsar Filtrar, el PDF tiene que seguir coincidiendo con la tabla
   que está viendo. */
const aplicados = reactive({ startDate: '', endDate: '', module: null, action: null });

const paramsDeFiltros = () => {
  const params = {};
  if (aplicados.startDate) params.startDate = aplicados.startDate;
  if (aplicados.endDate) params.endDate = aplicados.endDate;
  if (aplicados.module) params.module = aplicados.module;
  if (aplicados.action) params.action = aplicados.action;
  return params;
};

const formatDate = (value) => {
  if (!value) return '';
  return new Date(value).toLocaleString('es-GT');
};

const mensajeDeError = (error, porDefecto) => error?.response?.data?.message || porDefecto;

const getLogs = async () => {
  try {
    const res = await api.get(API_URL, { params: { ...paramsDeFiltros(), page: page.value, limit: PER_PAGE } });

    logs.value = res.data.data;
    totalPages.value = res.data.totalPages || 1;
    total.value = res.data.total || 0;
  } catch (error) {
    console.error('Error al obtener la bitácora de auditoría:', error);
    if (error?.response?.status === 400) {
      Swal.fire({ icon: 'warning', title: 'Filtros no válidos', text: mensajeDeError(error, 'Revise las fechas.') });
    }
  }
};

const applyFilters = () => {
  Object.assign(aplicados, filters);
  page.value = 1;
  getLogs();
};

/* ── Exportación a PDF ─────────────────────────────────────────────────────
   El servidor entrega todos los registros de los filtros aplicados y, en la
   misma petición, deja constancia en la bitácora de quién los descargó. Aquí
   sólo se arma el documento. */
const exportarPdf = async () => {
  exportando.value = true;
  try {
    const { data } = await api.get(`${API_URL}/exportar`, { params: paramsDeFiltros() });
    generarPdf(data);

    // La descarga ya está en la bitácora: se recarga para que se vea.
    page.value = 1;
    await getLogs();

    Swal.fire({
      icon: 'success',
      title: 'PDF generado',
      text: `Se exportaron ${data.total.toLocaleString('es-GT')} registro(s). La descarga quedó registrada en la bitácora.`,
      timer: 3500,
      showConfirmButton: false,
    });
  } catch (error) {
    console.error('Error al exportar la bitácora:', error);
    Swal.fire({ icon: 'error', title: 'No se pudo exportar', text: mensajeDeError(error, 'Intente de nuevo en unos minutos.') });
  } finally {
    exportando.value = false;
  }
};

const generarPdf = ({ data, total: cantidad, filtros, generadoEn, generadoPor }) => {
  const doc = new jsPDF('landscape');
  const anchoPag = doc.internal.pageSize.getWidth();
  const azul = [0, 41, 82];
  const autor = `${generadoPor?.nombre || 'Usuario'} (${generadoPor?.correo || 'sin correo'})`;

  // --- Banda de título ---
  doc.setFillColor(...azul);
  doc.rect(0, 0, anchoPag, 26, 'F');
  doc.setTextColor(255, 255, 255);
  doc.setFontSize(15);
  doc.setFont('helvetica', 'bold');
  doc.text('Bitácora de Auditoría', 14, 12);
  doc.setFontSize(9);
  doc.setFont('helvetica', 'normal');
  doc.text('Ministerio de Educación de Guatemala · Sistema DIGIKAL', 14, 19);

  // --- Datos de la exportación ---
  doc.setTextColor(71, 85, 105);
  doc.setFontSize(9);
  doc.text(`Generado: ${new Date(generadoEn).toLocaleString('es-GT')}`, 14, 33);
  doc.text(`Generado por: ${autor}`, 14, 38);
  doc.text(`Filtros: ${filtros}`, 14, 43);
  doc.setFont('helvetica', 'bold');
  doc.setTextColor(...azul);
  doc.text(`${cantidad.toLocaleString('es-GT')} registro(s)`, 14, 49);

  autoTable(doc, {
    startY: 53,
    head: [['Fecha/Hora', 'Usuario', 'Correo', 'Acción', 'Módulo', 'Descripción', 'Estado']],
    body: data.map((r) => ([
      formatDate(r.createdAt),
      r.userName || 'Desconocido',
      r.userEmail || '—',
      r.action,
      r.module,
      r.description || '',
      r.status === 'SUCCESS' ? 'OK' : 'ERROR',
    ])),
    styles: { fontSize: 7, cellPadding: 1.6, overflow: 'linebreak' },
    headStyles: { fillColor: azul, textColor: 255, fontStyle: 'bold' },
    alternateRowStyles: { fillColor: [232, 238, 244] },
    columnStyles: {
      0: { cellWidth: 35 }, // "13/11/2026, 9:43:33 a. m." en una sola línea
      1: { cellWidth: 28 },
      2: { cellWidth: 40 },
      3: { cellWidth: 34 },
      4: { cellWidth: 24 },
      6: { cellWidth: 14, halign: 'center' },
    },
    margin: { bottom: 16 },
  });

  // Pie en cada hoja: quién lo generó y "Página X de Y" (el total sólo se
  // conoce al terminar la tabla).
  const paginas = doc.internal.getNumberOfPages();
  for (let i = 1; i <= paginas; i++) {
    doc.setPage(i);
    const alto = doc.internal.pageSize.getHeight();
    doc.setFontSize(7.5);
    doc.setFont('helvetica', 'normal');
    doc.setTextColor(148, 163, 184);
    doc.text(`DIGIKAL · MINEDUC · Documento de uso interno generado por ${autor}`, 14, alto - 8);
    doc.text(`Página ${i} de ${paginas}`, anchoPag - 14, alto - 8, { align: 'right' });
  }

  // Fecha local (en-CA da AAAA-MM-DD) para que el nombre no salte de día de
  // noche, como pasaría con toISOString, que está en UTC.
  doc.save(`bitacora_auditoria_${new Date().toLocaleDateString('en-CA')}.pdf`);
};

onMounted(() => {
  getLogs();
});
</script>

<style scoped>
.admin-table {
  border-radius: 4px;
}

.table-size {
  width: 90vw;
  justify-self: center;
}

.text-indigo-darken-4 {
  color: #002952 !important;
}

.bg-indigo-darken-4 {
  background-color: #002952 !important;
}

.v-table th {
  text-transform: uppercase !important;
  letter-spacing: 1px !important;
  font-size: 0.75rem !important;
}
</style>
