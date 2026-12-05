// #168: where the label of a mark outside the map stands: on the line from
// the middle of the map to the mark, where it meets the strip along the edge
// that is kept clear (`inset` pixels, or as many at each edge as the buttons
// of the map take); and the angle of its arrow, in degrees clockwise from up.
// A mark inside the map, the strips included, has no label.
export function edge(point, size, inset) {
  const outside = point.x < 0 || point.y < 0 || point.x > size.width || point.y > size.height
  if (!outside) return null

  const room = strips(inset)
  const middle = { x: size.width / 2, y: size.height / 2 }
  const run = point.x - middle.x
  const rise = point.y - middle.y
  const reach = Math.min(
    run === 0 ? Infinity : (middle.x - (run > 0 ? room.right : room.left)) / Math.abs(run),
    rise === 0 ? Infinity : (middle.y - (rise > 0 ? room.bottom : room.top)) / Math.abs(rise)
  )
  const angle = (Math.round(Math.atan2(run, -rise) * 180 / Math.PI) + 360) % 360
  return { x: Math.round(middle.x + run * reach), y: Math.round(middle.y + rise * reach), angle }
}

// How far, in per cent of its own size, a label is moved from its point so
// that it stands whole inside the map: inwards from a point on an edge, and
// centred on a point between the edges.
export function standing(point, size, inset) {
  const room = strips(inset)
  const along = (place, least, most) => (place <= least ? 0 : place >= most ? -100 : -50)
  return { x: along(point.x, room.left, size.width - room.right), y: along(point.y, room.top, size.height - room.bottom) }
}

// How far the map moves, in pixels, so that a box on it (the details of a
// mark) stands clear of the strips along its edges: none when it does.
export function clearance(box, size, inset) {
  const room = strips(inset)
  const shift = (low, high, least, most) => (low < least ? least - low : high > most ? most - high : 0)
  return { x: shift(box.left, box.right, room.left, size.width - room.right), y: shift(box.top, box.bottom, room.top, size.height - room.bottom) }
}

function strips(inset) {
  return typeof inset === "number" ? { top: inset, right: inset, bottom: inset, left: inset } : inset
}
