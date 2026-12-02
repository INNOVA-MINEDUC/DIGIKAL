<template>
  <!-- Va dentro de la barra de filtros de la tabla (TableView). -->
  <v-autocomplete
    v-model="departamento"
    :items="departamentos"
    label="Departamento"
    placeholder="Todos los departamentos"
    prepend-inner-icon="mdi-map"
    variant="outlined"
    density="compact"
    hide-details
    clearable
    auto-select-first
    :disabled="store.loading"
    class="filtro-ubicacion__campo"
  />

  <v-autocomplete
    v-model="municipio"
    :items="municipios"
    label="Municipio"
    :placeholder="departamento ? 'Todos los municipios' : 'Elija primero un departamento'"
    prepend-inner-icon="mdi-map-marker"
    variant="outlined"
    density="compact"
    hide-details
    clearable
    auto-select-first
    :disabled="!departamento || store.loading"
    class="filtro-ubicacion__campo"
  />
</template>

<script setup>
/* Filtro de departamento y municipio del dashboard, dentro de la barra de
   filtros de la tabla de establecimientos.

   Es otra forma de hacer lo mismo que el clic en el mapa: escribe la selección
   en el mapStore y pide los datos con `fetchDashboard({ dept, muni })`, así que
   indicadores, mapa y tabla quedan con el mismo filtro. El mapa escucha el
   mapStore y hace el zoom solo; y al revés, un clic en el mapa actualiza estos
   selectores porque leen del mismo store.

   Las listas salen del mismo GeoJSON que dibuja el mapa: el backend ya sabe
   traducir esos nombres a los del API (ver DashboardController), así que no hay
   una segunda grafía que mantener. */
import { computed } from 'vue'
import { useMapStore } from '@/stores/mapStore'
import { useEstablecimientosStore } from '@/stores/escuelasStore'
import departamentosGeo from '@/helpers/Departamentos2.json'
import municipiosGeo from '@/helpers/Municipios2.json'

const mapStore = useMapStore()
const store = useEstablecimientosStore()

const ordenar = (a, b) => a.localeCompare(b, 'es')

const departamentos = [...new Set(departamentosGeo.features.map((f) => f.properties.departamen))].sort(ordenar)

const municipiosPorDepartamento = {}
for (const { properties: { departamen, municipio } } of municipiosGeo.features) {
  (municipiosPorDepartamento[departamen] ||= []).push(municipio)
}
Object.values(municipiosPorDepartamento).forEach((lista) => lista.sort(ordenar))

const departamento = computed({
  get: () => mapStore.departamento ?? null,
  // Cambiar de departamento descarta el municipio anterior.
  set: (valor) => seleccionar(valor || null, null),
})

const municipio = computed({
  get: () => mapStore.municipio ?? null,
  set: (valor) => seleccionar(departamento.value, valor || null),
})

const municipios = computed(() => municipiosPorDepartamento[departamento.value] || [])

function seleccionar(dep, mun) {
  if (dep === (mapStore.departamento ?? null) && mun === (mapStore.municipio ?? null)) return

  if (dep) {
    mapStore.setSelection({ type: mun ? 'municipio' : 'departamento', departamento: dep, municipio: mun })
  } else {
    mapStore.reset()
  }

  store.fetchDashboard({ dept: dep, muni: mun, pagina: 1 })
}

</script>

<style scoped>
.filtro-ubicacion__campo {
  flex: 1 1 200px;
  max-width: 260px;
}

@media (max-width: 600px) {
  .filtro-ubicacion__campo {
    max-width: 100%;
    flex: 1 1 auto;
  }
}
</style>
