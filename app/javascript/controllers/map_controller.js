import { Controller } from "@hotwired/stimulus"
import { clearance, edge, standing } from "map/edges"

// One pmtiles reader per page session keeps what it has read of the map file.
let protocol

// Pixels kept clear beyond a button of the map: half the width of a car's
// mark and a little more.
const MARK = 24
// #168: from this zoom, the level of a block, the sites without a call are drawn.
const BLOCK = 15
// WCAG 2.5.8: a press finds a site without a call within half of 24 px.
const REACH = 12
// The arrow of a label at the edge: Heroicons outline, arrow-up.
const UP = "M4.5 10.5 12 3m0 0 7.5 7.5M12 3v18"
const SVG = "http://www.w3.org/2000/svg"
const NOTHING = { type: "FeatureCollection", features: [] }

// DSP-05, DSP-02, DYN-12: the map of Latvia from the system's own map file,
// with a marker for every site listed in the page, and one for every tracked
// car at its newest position (TRK-03). MapLibre GL and pmtiles
// load only here, so other pages never download them. A refresh of the page
// keeps the map and brings the markers up to date.
export default class extends Controller {
  static targets = [ "canvas", "site", "car", "way", "unavailable" ]
  static values = {
    tiles: String, pmtiles: String, attribution: String, center: Array, zoom: Number, open: String,
    // #168: where the sites without a call are read, the pages of sites, and
    // the shape of a car's arrowhead (MapsHelper::ARROW).
    places: String, sites: String, arrow: String,
    interactive: { type: Boolean, default: true }, fit: Boolean,
    // USR-10: the words the library shows, in the language of the page.
    zoomInText: String, zoomOutText: String, attributionText: String, titleText: String, markerText: String, closeText: String
  }

  async connect() {
    // A disconnect, or a disconnect and a new connect, while the libraries
    // load leaves this connect without a map to draw.
    const visit = this.visit = Symbol("visit")
    this.markers = new Map()
    this.cars = new Map()
    // #208: the minutes of a waiting call beside its square follow the
    // column, which counts them on once a minute (DYN-03).
    this.clock = setInterval(() => this.recount(), 60_000)
    this.sync = this.sync.bind(this)
    this.show = this.show.bind(this)
    this.pick = this.pick.bind(this)
    const [ maplibregl, { style, themeOf }, pmtiles ] =
      await Promise.all([ import("maplibre-gl"), import("map/style"), this.loadPmtiles() ])
    if (this.visit !== visit) return

    this.maplibregl = maplibregl
    protocol ??= new pmtiles.Protocol()
    maplibregl.addProtocol("pmtiles", protocol.tile)
    const tiles = new URL(this.tilesValue, document.baseURI)
    // USR-09: the map in the colours of the page's theme, drawn again when
    // that theme is another: the device that the page follows has turned, or
    // a refresh of the page, which keeps the map, has brought another mark.
    this.device = window.matchMedia("(prefers-color-scheme: dark)")
    const drawn = (theme) => style(`pmtiles://${tiles}`, this.attributionValue, theme)
    this.recolour = () => {
      const theme = themeOf(document, this.device.matches)
      if (theme === this.theme) return

      this.theme = theme
      // A whole new style, so that its load draws the layers of the marks
      // again in the colours of the new theme.
      this.map?.setStyle(drawn(theme), { diff: false })
    }
    this.theme = themeOf(document, this.device.matches)
    if (!this.create(maplibregl, drawn)) return

    if (this.interactiveValue) {
      this.map.addControl(new maplibregl.NavigationControl({ showCompass: false }), "bottom-right")
    }
    this.map.on("style.load", () => this.overlay())
    this.map.on("move", () => this.markEdges())
    this.map.on("resize", () => this.markEdges())
    // #217: once the map has drawn, and after every move, each label finds its
    // side; in the next frame, when the marks stand at their new places.
    for (const moment of [ "move", "resize", "idle" ]) this.map.on(moment, () => this.settleLabels())
    if (this.placesValue) this.watchPlaces()
    this.sync()
    if (this.fitValue) this.fit()
    this.markers.get(this.openValue)?.togglePopup()
    document.addEventListener("turbo:morph", this.sync)
    document.addEventListener("turbo:morph", this.recolour)
    window.addEventListener("board:show", this.show)
    window.addEventListener("board:pick", this.pick)
    this.device.addEventListener("change", this.recolour)
  }

  // #331: a browser that draws no WebGL gets no map from the library, which
  // says so by throwing; the place of the map then says why, and the rest of
  // the page works.
  create(maplibregl, drawn) {
    try {
      this.map = new maplibregl.Map({
        container: this.canvasTarget,
        style: drawn(this.theme),
        center: this.centerValue,
        zoom: this.zoomValue,
        minZoom: 6,
        maxZoom: 18,
        maxBounds: [ [ 19.5, 55.0 ], [ 29.5, 58.6 ] ],
        interactive: this.interactiveValue,
        locale: {
          "NavigationControl.ZoomIn": this.zoomInTextValue, "NavigationControl.ZoomOut": this.zoomOutTextValue,
          "AttributionControl.ToggleAttribution": this.attributionTextValue, "Map.Title": this.titleTextValue,
          "Marker.Title": this.markerTextValue, "Popup.Close": this.closeTextValue
        },
        attributionControl: { compact: false }
      })
    } catch {
      this.unavailableTarget.hidden = false
      return false
    }
    return true
  }

  disconnect() {
    clearInterval(this.clock)
    cancelAnimationFrame(this.labelFrame)
    this.visit = null
    document.removeEventListener("turbo:morph", this.sync)
    document.removeEventListener("turbo:morph", this.recolour)
    window.removeEventListener("board:show", this.show)
    window.removeEventListener("board:pick", this.pick)
    this.device?.removeEventListener("change", this.recolour)
    this.map?.remove()
    this.map = null
  }

  // The browser build of pmtiles is a classic script, loaded once per page.
  loadPmtiles() {
    if (window.pmtiles) return Promise.resolve(window.pmtiles)

    return new Promise((resolve, reject) => {
      const script = document.createElement("script")
      script.src = this.pmtilesValue
      script.onload = () => resolve(window.pmtiles)
      script.onerror = reject
      document.head.append(script)
    })
  }

  // One marker for every site in the page: new ones are added, changed ones
  // redrawn, and the ones no longer listed removed.
  sync() {
    if (!this.map) return

    const listed = new Set(this.siteTargets.map((site) => site.id))
    for (const [ id, marker ] of this.markers) {
      if (!listed.has(id)) {
        marker.remove()
        this.markers.delete(id)
      }
    }
    for (const site of this.siteTargets) this.draw(this.markers.get(site.id) ?? this.add(site), site)

    const tracked = new Set(this.carTargets.map((car) => car.id))
    for (const [ id, marker ] of this.cars) {
      if (!tracked.has(id)) {
        marker.remove()
        this.cars.delete(id)
      }
    }
    for (const car of this.carTargets) this.place(this.cars.get(car.id) ?? this.addCar(car), car)
    this.drawWays()
    this.markEdges()
    this.settleLabels()
  }

  // #168: the layers the map draws itself, under the marks: the sites without
  // a call, from zoom 15, as grey squares; and the dashed way from the nearest
  // free car to each waiting call. A new style drops them; its load draws
  // them again, in the colours of the page's theme.
  overlay() {
    const colour = (name) => getComputedStyle(this.element).getPropertyValue(name).trim()
    this.map.addSource("ways", { type: "geojson", data: NOTHING })
    this.map.addLayer({ id: "ways", type: "line", source: "ways",
                        paint: { "line-color": colour("--mark-wait"), "line-width": 2, "line-dasharray": [ 4, 4 ] } })
    if (this.placesValue) {
      this.map.addImage("idle-site", this.square(colour("--mark-idle"), colour("--mark-paper")), { pixelRatio: 2 })
      this.map.addSource("idle-sites", { type: "geojson", data: this.places ?? NOTHING })
      this.map.addLayer({ id: "idle-sites", type: "symbol", source: "idle-sites", minzoom: BLOCK,
                          layout: { "icon-image": "idle-site", "icon-allow-overlap": true, "icon-ignore-placement": true } })
    }
    // #174: the site chosen in the form of a new call, joined to its car.
    this.map.addSource("pick", { type: "geojson", data: this.picked ?? NOTHING })
    this.map.addLayer({ id: "pick-way", type: "line", source: "pick", filter: [ "==", "$type", "LineString" ],
                        paint: { "line-color": colour("--mark-wait"), "line-width": 3, "line-dasharray": [ 2, 2 ] } })
    this.map.addLayer({ id: "pick-site", type: "circle", source: "pick", filter: [ "==", "$type", "Point" ],
                        paint: { "circle-radius": 10, "circle-color": colour("--mark-wait"),
                                 "circle-stroke-width": 3, "circle-stroke-color": colour("--mark-paper") } })
    this.drawWays()
  }

  // #174: the site chosen in the form of a new call, brought into view and
  // joined to the car it is offered; nothing once the form is closed.
  pick({ detail: { place, from } = {} }) {
    const features = []
    if (place) features.push({ type: "Feature", geometry: { type: "Point", coordinates: place }, properties: {} })
    if (place && from) features.push({ type: "Feature", geometry: { type: "LineString", coordinates: [ from, place ] }, properties: {} })
    this.picked = { type: "FeatureCollection", features }
    this.map?.getSource("pick")?.setData(this.picked)
    if (place) this.map?.flyTo({ center: place, zoom: Math.max(this.map.getZoom(), 14) })
  }

  // A grey square of 12 px with a border of 2, drawn at twice its size.
  square(fill, border) {
    const canvas = document.createElement("canvas")
    canvas.width = canvas.height = 24
    const pen = canvas.getContext("2d")
    pen.fillStyle = border
    pen.fillRect(0, 0, 24, 24)
    pen.fillStyle = fill
    pen.fillRect(4, 4, 16, 16)
    return pen.getImageData(0, 0, 24, 24)
  }

  // #168: every site under an active contract, read once; a press on one
  // tells its name and number.
  async watchPlaces() {
    this.map.on("click", ({ point }) => this.press(point))
    this.map.on("mouseenter", "idle-sites", () => { this.map.getCanvas().style.cursor = "pointer" })
    this.map.on("mouseleave", "idle-sites", () => { this.map.getCanvas().style.cursor = "" })
    const response = await fetch(this.placesValue, { headers: { Accept: "application/json" } })
    if (!response.ok) return

    const sites = await response.json()
    this.places = {
      type: "FeatureCollection",
      features: sites.map(([ id, longitude, latitude, number, name ]) => (
        { type: "Feature", geometry: { type: "Point", coordinates: [ longitude, latitude ] }, properties: { id, number, name } }))
    }
    this.map?.getSource("idle-sites")?.setData(this.places)
  }

  // The square of 12 px is a target of 24: the nearest site within its reach.
  press(point) {
    if (!this.map.getLayer("idle-sites")) return

    const near = this.map.queryRenderedFeatures([ [ point.x - REACH, point.y - REACH ], [ point.x + REACH, point.y + REACH ] ],
                                                { layers: [ "idle-sites" ] })
    const site = near.toSorted((one, other) => this.away(one, point) - this.away(other, point))[0]
    if (site) this.tell(site)
  }

  away({ geometry: { coordinates } }, point) {
    const place = this.map.project(coordinates)
    return Math.hypot(place.x - point.x, place.y - point.y)
  }

  tell({ geometry: { coordinates }, properties: { id, number, name } }) {
    const details = document.createElement("div")
    details.className = "map-popup"
    const title = document.createElement("a")
    title.className = "map-popup-title"
    title.href = `${this.sitesValue}/${id}`
    title.textContent = name
    const line = document.createElement("span")
    line.className = "secondary"
    line.textContent = number
    details.append(title, line)
    const popup = new this.maplibregl.Popup({ offset: 8, maxWidth: "min(20rem, 80vw)" })
    popup.on("open", () => this.keepClear(popup))
    popup.setLngLat(coordinates).setDOMContent(details).addTo(this.map)
  }

  // #168: the details of a mark stand clear of the buttons of the map; the
  // map moves under them as far as they would be covered.
  keepClear(popup) {
    if (!this.interactiveValue) return

    const map = this.canvasTarget.getBoundingClientRect()
    const box = popup.getElement().getBoundingClientRect()
    const { x, y } = clearance({ left: box.left - map.left, top: box.top - map.top, right: box.right - map.left, bottom: box.bottom - map.top },
                               { width: map.width, height: map.height }, this.room())
    if (x !== 0 || y !== 0) this.map.panBy([ -x, -y ], { duration: 0 })
  }

  // #168: the way of the nearest free car to each waiting call, and the
  // distance beside the call sign of that car.
  drawWays() {
    const lines = this.wayTargets.map(({ dataset: { from, to } }) => (
      { type: "Feature", geometry: { type: "LineString", coordinates: [ JSON.parse(from), JSON.parse(to) ] }, properties: { from, to } }))
    this.map.getSource("ways")?.setData({ type: "FeatureCollection", features: lines })
    for (const { dataset: { car, distance } } of this.wayTargets) {
      const plate = this.cars.get(car)?.getElement().querySelector(".map-number")
      if (!plate || plate.querySelector("i")) continue

      const far = document.createElement("i")
      far.textContent = distance
      plate.append(" ", far)
    }
  }

  // #217: the label of a site stands at the right of its square, or at its
  // left where the right has no room in the map or meets the attribution
  // line, or under it where neither side has room; at the right when no
  // place has room.
  settleLabels() {
    cancelAnimationFrame(this.labelFrame)
    this.labelFrame = requestAnimationFrame(() => this.sideLabels())
  }

  sideLabels() {
    if (!this.map) return

    const map = this.canvasTarget.getBoundingClientRect()
    const credit = this.canvasTarget.querySelector(".maplibregl-ctrl-attrib")?.getBoundingClientRect()
    const meets = (one, other) => one.left < other.right && other.left < one.right && one.top < other.bottom && other.top < one.bottom
    // #243: the label of a car beside its arrowhead as well as that of a site,
    // and none over another mark or over a label placed before it.
    const marks = [ ...this.markers.values(), ...this.cars.values() ]
    const squares = marks.map((marker) => marker.getElement().getBoundingClientRect())
    const placed = []
    marks.forEach((marker, index) => {
      const button = marker.getElement()
      const label = button.querySelector(".map-number")
      if (!label) return

      const square = squares[index]
      const middle = (square.top + square.bottom) / 2
      const [ width, height, gap ] = [ label.offsetWidth, label.offsetHeight, 4 ]
      const right = { left: square.right + gap, right: square.right + gap + width, top: middle - height / 2, bottom: middle + height / 2 }
      const left = { ...right, left: square.left - gap - width, right: square.left - gap }
      const centre = (square.left + square.right) / 2
      const below = { left: centre - width / 2, right: centre + width / 2, top: square.bottom + gap, bottom: square.bottom + gap + height }
      const clear = (box) => !squares.some((other, at) => at !== index && meets(box, other)) && !placed.some((other) => meets(box, other))
      const free = (box) => box.left >= map.left && box.right <= map.right && box.bottom <= map.bottom && !(credit && meets(box, credit)) && clear(box)
      const [ side, box ] = Object.entries({ right, left, below }).find(([ , each ]) => free(each)) ?? [ "right", right ]
      button.dataset.side = side
      placed.push(box)
    })
  }

  // #168: a label at the edge of the map for each site of an active call and
  // each car on a call outside the view; a press brings it into view.
  markEdges() {
    if (!this.interactiveValue) return

    this.edges ??= Object.assign(document.createElement("div"), { className: "map-edges" })
    if (!this.edges.isConnected) this.canvasTarget.append(this.edges)
    const size = { width: this.canvasTarget.clientWidth, height: this.canvasTarget.clientHeight }
    const room = this.room()
    const busy = (element) => element.dataset.sign || element.dataset.kind || element.dataset.sos ||
                              element.dataset.status === "dispatched" || element.dataset.status === "on-scene"
    const marks = [ ...this.markers.values(), ...this.cars.values() ]
      .filter((marker) => busy(marker.getElement()) && marker.getElement().dataset.sign !== "idle")
    const labels = marks.flatMap((marker) => {
      const place = edge(this.map.project(marker.getLngLat()), size, room)
      return place ? [ this.edgeLabel(marker, place, standing(place, size, room)) ] : []
    })
    this.edges.replaceChildren(...labels)
  }

  edgeLabel(marker, { x, y, angle }, moved) {
    const label = document.createElement("button")
    label.type = "button"
    label.className = "map-edge"
    label.style.left = `${x}px`
    label.style.top = `${y}px`
    label.style.transform = `translate(${moved.x}%, ${moved.y}%)`
    label.setAttribute("aria-label", marker.getElement().getAttribute("aria-label"))
    const arrow = document.createElementNS(SVG, "svg")
    arrow.setAttribute("viewBox", "0 0 24 24")
    arrow.setAttribute("aria-hidden", "true")
    arrow.style.transform = `rotate(${angle}deg)`
    const line = document.createElementNS(SVG, "path")
    line.setAttribute("d", UP)
    line.setAttribute("stroke-linecap", "round")
    line.setAttribute("stroke-linejoin", "round")
    arrow.append(line)
    label.append(arrow, marker.number)
    label.addEventListener("click", () => this.map.easeTo({ center: marker.getLngLat() }))
    return label
  }

  // TRK-03, #168: a car's mark is an arrowhead with its call sign beside it;
  // its name says its status and how old its position is.
  addCar(car) {
    const element = document.createElement("div")
    element.className = "car-marker"
    element.setAttribute("role", "img")
    const arrow = document.createElementNS(SVG, "svg")
    arrow.setAttribute("class", "car-arrow")
    arrow.setAttribute("viewBox", "0 0 20 20")
    arrow.setAttribute("aria-hidden", "true")
    const shape = document.createElementNS(SVG, "path")
    shape.setAttribute("d", this.arrowValue)
    arrow.append(shape)
    element.append(arrow, Object.assign(document.createElement("span"), { className: "map-number" }))
    const marker = new this.maplibregl.Marker({ element })
    marker.setLngLat([ Number(car.dataset.longitude), Number(car.dataset.latitude) ]).addTo(this.map)
    this.cars.set(car.id, marker)
    return marker
  }

  place(marker, car) {
    const { latitude, longitude, sign, status, label, heading, sos } = car.dataset
    const element = marker.getElement()
    marker.setLngLat([ Number(longitude), Number(latitude) ])
    marker.number = sign
    element.querySelector(".map-number").textContent = sign
    element.querySelector(".car-arrow").style.transform = `rotate(${Number(heading ?? 0)}deg)`
    element.dataset.status = status
    if (sos) element.dataset.sos = sos
    else delete element.dataset.sos
    element.setAttribute("aria-label", label)
  }

  add(site) {
    const button = document.createElement("button")
    button.type = "button"
    button.className = "map-marker"
    const popup = new this.maplibregl.Popup({ offset: 14, maxWidth: "min(20rem, 80vw)" })
    popup.on("open", () => this.keepClear(popup))
    const marker = new this.maplibregl.Marker({ element: button }).setPopup(popup)
    marker.setLngLat([ Number(site.dataset.longitude), Number(site.dataset.latitude) ]).addTo(this.map)
    this.markers.set(site.id, marker)
    // DSP-03: the board marks the calls of the site picked here.
    button.addEventListener("click", () => this.dispatch("picked", { detail: { site: site.id } }))
    return marker
  }

  // DSP-05: the main screen opens on its cars and the sites of its active
  // calls, no nearer than zoom 15, and none of them under a button; without
  // them it stays on Riga.
  fit() {
    const marks = [ ...this.cars.values(), ...[ ...this.markers.values() ].filter((marker) => marker.getElement().dataset.priority !== "none") ]
    if (marks.length === 0) return

    const [ first, ...others ] = marks.map((marker) => marker.getLngLat())
    const bounds = others.reduce((all, place) => all.extend(place), new this.maplibregl.LngLatBounds(first, first))
    this.map.fitBounds(bounds, { maxZoom: 15, animate: false, padding: this.room() })
  }

  // The room at the edges of the map that its buttons and its credit take:
  // each keeps clear the strip along the edge where it hides least of the map,
  // and a mark more. A map too small for all of it keeps a mark at each edge.
  room() {
    const map = this.canvasTarget.getBoundingClientRect()
    const room = { top: MARK, right: MARK, bottom: MARK, left: MARK }
    for (const part of this.element.parentElement.querySelectorAll(".maplibregl-ctrl, [data-map-overlay]")) {
      const box = part.getBoundingClientRect()
      if (box.width === 0 || box.right <= map.left || box.left >= map.right || box.bottom <= map.top || box.top >= map.bottom) continue

      const strips = { top: box.bottom - map.top, right: map.right - box.left, bottom: map.bottom - box.top, left: box.right - map.left }
      const hidden = (edge) => strips[edge] * (edge === "top" || edge === "bottom" ? map.width : map.height)
      const edge = Object.keys(strips).reduce((least, other) => (hidden(other) < hidden(least) ? other : least))
      room[edge] = Math.max(room[edge], strips[edge] + MARK)
    }
    return room.top + room.bottom < map.height && room.left + room.right < map.width ? room : MARK
  }

  // DSP-03: a site chosen on the board, brought into view with its details.
  show({ detail: { site } }) {
    const marker = this.markers.get(site)
    if (!marker) return

    this.map.flyTo({ center: marker.getLngLat(), zoom: Math.max(this.map.getZoom(), 15) })
    for (const other of this.markers.values()) {
      if (other !== marker && other.getPopup().isOpen()) other.togglePopup()
    }
    if (!marker.getPopup().isOpen()) marker.togglePopup()
  }

  // #208: the minutes since the call was received, put anew into the words
  // the server wrote, beside the square and in its name.
  recount() {
    const now = Date.now()
    for (const marker of this.markers.values()) {
      if (!marker.waitingSince) continue

      const minutes = String(Math.max(0, Math.floor((now - Date.parse(marker.waitingSince)) / 60_000)))
      const button = marker.getElement()
      const wait = button.querySelector(".map-number i")
      if (wait) wait.textContent = wait.textContent.replace(/\d+/, minutes)
      button.setAttribute("aria-label", button.getAttribute("aria-label").replace(/(^\S+ )\d+/, `$1${minutes}`))
    }
  }

  // #168: a square with the sign of where the car of its call is, and its
  // number beside it; a site without a call is a grey square with its number.
  draw(marker, site) {
    const { latitude, longitude, priority, number, sign, wait, label, kind, origin, waitingSince } = site.dataset
    const button = marker.getElement()
    marker.setLngLat([ Number(longitude), Number(latitude) ])
    marker.number = number
    marker.waitingSince = waitingSince
    button.dataset.priority = priority
    // BR-21: the place of a crew's SOS is a red plate with its words.
    if (kind) {
      button.dataset.kind = kind
      button.textContent = number
      button.setAttribute("aria-label", label)
    } else {
      // The name begins with what the mark shows, so that it is the name
      // a reader who speaks to the page says (WCAG 2.5.3).
      button.setAttribute("aria-label", `${[ number, wait ].filter(Boolean).join(" ")}, ${label}`)
      button.dataset.sign = sign ?? "idle"
      // #278: a call taken from a partner, framed apart from the sites of ours.
      if (origin) button.dataset.origin = origin
      else delete button.dataset.origin
      const plate = Object.assign(document.createElement("span"), { className: "map-number", textContent: number })
      if (wait) plate.append(" ", Object.assign(document.createElement("i"), { textContent: wait }))
      button.replaceChildren(plate)
    }
    // New details only when they changed. Setting the content of an open
    // popup would move the focus, and on a phone the page, into it; there
    // the details are swapped in place.
    const details = site.firstElementChild
    if (marker.details === details.outerHTML) return

    marker.details = details.outerHTML
    const popup = marker.getPopup()
    const shown = popup.isOpen() && popup.getElement().querySelector(".map-popup")
    if (shown) shown.replaceWith(details.cloneNode(true))
    else popup.setDOMContent(details.cloneNode(true))
  }
}
