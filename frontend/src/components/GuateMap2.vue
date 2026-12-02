<template>
  <div id="chartdivmap"></div>
</template>

<script setup>
import { useMapStore } from "@/stores/mapStore"

import * as am5 from "@amcharts/amcharts5"
import * as am5map from "@amcharts/amcharts5/map"
import am5themes_Animated from "@amcharts/amcharts5/themes/Animated"
import { onMounted, onBeforeUnmount, watch } from "vue"
import { useEstablecimientosStore } from '@/stores/escuelasStore'

import guatemalaDepartamentos from "../helpers/Departamentos2.json"
import guatemalaMunicipios from "../helpers/Municipios2.json"

const mapStore = useMapStore()

// Helpers para comparar nombres del GeoJSON sin depender de mayúsculas/espacios.
const norm = (s) => (s ?? "").toString().trim().toLowerCase()
const nombreDep = (dc) => dc?.departamen || dc?.properties?.departamen || ""
const nombreMun = (dc) => dc?.municipio || dc?.properties?.municipio || ""

let root
let detenerSeguimiento = null

onMounted(() => {
  root = am5.Root.new("chartdivmap")
  root._logo.dispose()
  root.setThemes([am5themes_Animated.new(root)])

  const chart = root.container.children.push(
    am5map.MapChart.new(root, {
      panX: "none",
      panY: "none",
      // La rueda NO hace zoom: así capturarla no bloquea el scroll de la
      // página cuando el cursor está sobre el mapa. El zoom queda en los
      // botones +/- y en el clic sobre cada departamento.
      wheelX: "none",
      wheelY: "none",
      projection: am5map.geoMercator()
    })
  )

  // Botones de zoom, en reemplazo del zoom con rueda.
  chart.set("zoomControl", am5map.ZoomControl.new(root, {}))

  const establecimientosStore = useEstablecimientosStore()

  const handleSelection = async (type = "all", data = {}) => {
    // Al cambiar el filtro se vuelve a la primera página. La llamada y la
    // paginación las maneja el store (server-side).
    await establecimientosStore.fetchDashboard({
      dept: type === "all" ? null : data.departamen,
      muni: type === "all" ? null : data.municipio,
      pagina: 1,
    })

    mapStore.setSelection({
      type,
      departamento: data.departamen,
      municipio: data.municipio
    })
  }

  // Sólo carga la primera vez. Al volver del detalle de una escuela, el filtro,
  // la página y los datos siguen vivos en el store: no se resetea nada.
  establecimientosStore.iniciar()


  const departamentosSeries = chart.series.push(
    am5map.MapPolygonSeries.new(root, {
      geoJSON: guatemalaDepartamentos
    })
  )

  departamentosSeries.mapPolygons.template.setAll({
    tooltipText: "{departamen}",
    interactive: true,
    fill: am5.color("#0d3b5d")
  })

  departamentosSeries.mapPolygons.template.states.create("hover", {
    fill: am5.color("#1E5A7D")
  })

  const municipiosSeries = chart.series.push(
    am5map.MapPolygonSeries.new(root, { visible: false })
  )

  municipiosSeries.mapPolygons.template.setAll({
    tooltipText: "{municipio}",
    interactive: true,
    fill: am5.color("#0d3b5d")
  })

  municipiosSeries.mapPolygons.template.states.create("hover", {
    fill: am5.color("#1E5A7D")
  })

  const municipioSeleccionadoSeries = chart.series.push(
    am5map.MapPolygonSeries.new(root, { visible: false })
  )

  municipioSeleccionadoSeries.mapPolygons.template.setAll({
    tooltipText: "{municipio}",
    interactive: true,
    fill: am5.color("#0d3b5d")
  })

  municipioSeleccionadoSeries.mapPolygons.template.states.create("hover", {
    fill: am5.color("#1E5A7D")
  })

  const backContainer = chart.children.push(
    am5.Container.new(root, {
      x: am5.p100,
      centerX: am5.p100,
      dx: -10,
      y: 30,
      layout: root.horizontalLayout,
      cursorOverStyle: "pointer",
      background: am5.RoundedRectangle.new(root, {
        fill: am5.color(0xffffff),
        fillOpacity: 0.2
      }),
      visible: false
    })
  )


  backContainer.children.push(
    am5.Label.new(root, {
      text: "🔙 Regresar",
      centerY: am5.p50
    })
  )

  let lastDepartamentoDataItem = null

  // Lo que el mapa muestra en este momento. Sirve para que, cuando el mapStore
  // cambia por un clic en el propio mapa, el seguimiento de abajo no vuelva a
  // hacer el mismo zoom.
  let vista = { dep: null, mun: null }

  // Zoom a un departamento + mostrar sus municipios. `cargarDatos` distingue el
  // clic del usuario (pide datos, resetea a página 1) de la restauración al
  // volver del detalle (sólo visual: los datos y la página ya están en el store).
  const mostrarDepartamento = (dataItem, { cargarDatos = false } = {}) => {
    const data = dataItem.dataContext
    if (cargarDatos) handleSelection("departamento", data)

    lastDepartamentoDataItem = dataItem
    vista = { dep: nombreDep(data), mun: null }

    const depData = norm(nombreDep(data))
    const filtered = guatemalaMunicipios.features.filter(
      (f) => norm(f?.properties?.departamen) === depData
    )

    if (filtered.length === 0) {
      console.warn("No se encontraron municipios para este departamento")
      return
    }

    const filteredMunicipios = { type: "FeatureCollection", features: filtered }
    const zoomAnimation = departamentosSeries.zoomToDataItem(dataItem)

    Promise.all([zoomAnimation.waitForStop()]).then(() => {
      municipiosSeries.set("geoJSON", filteredMunicipios)
      municipiosSeries.show()
      departamentosSeries.hide(100)
      backContainer.show()
    })
  }

  // Zoom a un municipio concreto (mismo esquema cargarDatos que arriba).
  const mostrarMunicipio = (dataItem, { cargarDatos = false } = {}) => {
    const data = dataItem.dataContext
    if (cargarDatos) handleSelection("municipio", data)
    vista = { dep: nombreDep(data), mun: nombreMun(data) }

    const munData = norm(nombreMun(data))
    const filtered = guatemalaMunicipios.features.filter(
      (f) => norm(f?.properties?.municipio) === munData
    )

    const municipioUnico = { type: "FeatureCollection", features: filtered }
    const zoomAnimation = municipiosSeries.zoomToDataItem(dataItem)

    Promise.all([zoomAnimation.waitForStop()]).then(() => {
      municipioSeleccionadoSeries.set("geoJSON", municipioUnico)
      municipioSeleccionadoSeries.show()
      municipiosSeries.hide(100)
      backContainer.show()
    })
  }

  departamentosSeries.mapPolygons.template.events.on("click", (ev) => {
    mostrarDepartamento(ev.target.dataItem, { cargarDatos: true })
  })

  municipiosSeries.mapPolygons.template.events.on("click", (ev) => {
    mostrarMunicipio(ev.target.dataItem, { cargarDatos: true })
  })


  // Vista completa del país.
  const mostrarPais = () => {
    vista = { dep: null, mun: null }
    chart.goHome()
    departamentosSeries.show()
    municipiosSeries.hide()
    municipioSeleccionadoSeries.hide()
    backContainer.hide()
  }

  backContainer.events.on("click", () => {
    if (municipioSeleccionadoSeries.get("visible")) {
      municipioSeleccionadoSeries.hide()
      municipiosSeries.show()

      if (lastDepartamentoDataItem) {
        vista = { dep: nombreDep(lastDepartamentoDataItem.dataContext), mun: null }
        departamentosSeries.zoomToDataItem(lastDepartamentoDataItem)
        handleSelection("departamento", {
          departamen: lastDepartamentoDataItem.dataContext.departamen
        })
      }
    } else {
      mostrarPais()

      mapStore.reset()

      handleSelection("all")

    }
  })

  // ── Seguimiento del filtro de ubicación ──────────────────────────────────
  // Los selectores de departamento y municipio del dashboard escriben en el
  // mapStore y piden los datos. Aquí sólo se mueve el mapa para que muestre lo
  // mismo; si ya lo muestra (porque el cambio vino de un clic en el mapa), no
  // se hace nada.
  const irA = (dep, mun) => {
    if (norm(dep) === norm(vista.dep) && norm(mun) === norm(vista.mun)) return
    if (!dep) return mostrarPais()

    const diDep = departamentosSeries.dataItems.find(
      (di) => norm(nombreDep(di.dataContext)) === norm(dep)
    )
    if (!diDep) return

    municipioSeleccionadoSeries.hide()

    // El municipio se busca cuando la serie termine de cargar los municipios
    // del departamento, igual que en la restauración de más abajo.
    if (mun) {
      const disposer = municipiosSeries.events.on("datavalidated", () => {
        disposer.dispose()
        const diMun = municipiosSeries.dataItems.find(
          (di) => norm(nombreMun(di.dataContext)) === norm(mun)
        )
        if (diMun) mostrarMunicipio(diMun)
      })
    }

    mostrarDepartamento(diDep)
  }

  detenerSeguimiento = watch(
    () => [mapStore.departamento, mapStore.municipio],
    ([dep, mun]) => irA(dep, mun)
  )

  // ── Restauración de la vista del mapa ────────────────────────────────────
  // Al volver del detalle (o tras un F5) se reconstruye el mapa desde cero. Si
  // había un departamento/municipio seleccionado, se vuelve a hacer el zoom sin
  // pedir datos (los datos y la página ya están en el store), para que el mapa
  // aparezca donde el usuario lo dejó y no en la vista completa.
  let yaRestaurado = false
  departamentosSeries.events.on("datavalidated", () => {
    if (yaRestaurado) return
    yaRestaurado = true

    const tipo = mapStore.type
    if ((tipo !== "departamento" && tipo !== "municipio") || !mapStore.departamento) return

    const diDep = departamentosSeries.dataItems.find(
      (di) => norm(nombreDep(di.dataContext)) === norm(mapStore.departamento)
    )
    if (!diDep) return

    // Si además había un municipio seleccionado, se engancha para cuando la
    // serie de municipios de ese departamento termine de cargar.
    if (tipo === "municipio" && mapStore.municipio) {
      const disposer = municipiosSeries.events.on("datavalidated", () => {
        disposer.dispose()
        const diMun = municipiosSeries.dataItems.find(
          (di) => norm(nombreMun(di.dataContext)) === norm(mapStore.municipio)
        )
        if (diMun) mostrarMunicipio(diMun, { cargarDatos: false })
      })
    }

    mostrarDepartamento(diDep, { cargarDatos: false })
  })
})

onBeforeUnmount(() => {
  if (detenerSeguimiento) detenerSeguimiento()
  if (root) root.dispose()
})
</script>

<style scoped>
#chartdivmap {
  width: 100%;
  height: 600px;
  filter: drop-shadow(2px 20px 12px);
}

@media (max-width: 960px) {
  #chartdivmap { height: 480px; }
}

@media (max-width: 600px) {
  #chartdivmap { height: 360px; }
}
</style>
