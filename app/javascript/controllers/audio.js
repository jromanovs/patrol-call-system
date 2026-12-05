// DYN-19, #200: one sound output for the page session, as the browser asks.
// The strips of an SOS sound through it, and the header says while the
// browser holds it back; a move by a link keeps the page and its output.
let output

export const audio = () => (output ??= new AudioContext())
