const notes = [
  ["1", 60, "#ff7a74"], ["2", 62, "#ff9f43"], ["3", 64, "#f7d038"], ["4", 65, "#5dcc73"],
  ["5", 67, "#4fc0ec"], ["6", 69, "#a99bff"], ["7", 71, "#f78bc4"], ["1", 72, "#ff7a74"],
];
const song = [60, 60, 67, 67, 69, 69, 67, 65, 65, 64, 64, 62, 62, 60];
const samples = [60, 66, 72];
const board = document.getElementById("keys");
let context, buffers, step = 0;

async function load() {
  context = new AudioContext();
  buffers = Promise.all(samples.map(async (midi) => {
    const response = await fetch(`sound/${midi}.mp3`);
    return context.decodeAudioData(await response.arrayBuffer());
  }));
}

async function play(midi) {
  if (!context) load();
  context.resume();
  const ready = await buffers;
  const near = samples.reduce((a, b) => (Math.abs(b - midi) < Math.abs(a - midi) ? b : a));
  const source = new AudioBufferSourceNode(context, {
    buffer: ready[samples.indexOf(near)],
    playbackRate: 2 ** ((midi - near) / 12),
  });
  source.connect(context.destination);
  source.start();
}

function mark() {
  for (const key of board.children) key.toggleAttribute("data-next", Number(key.dataset.midi) === song[step]);
}

for (const [name, midi, color] of notes) {
  const key = document.createElement("button");
  key.type = "button";
  key.dataset.midi = midi;
  key.style.setProperty("--note", color);
  if (midi === 72) key.setAttribute("aria-label", "高音 1");
  key.innerHTML = `<svg viewBox="0 0 100 95" aria-hidden="true"><path d="M50 5 63 34 95 38 71 59 78 90 50 74 22 90 29 59 5 38 37 34Z"/></svg><span>${name}</span>`;
  const press = () => {
    play(midi);
    if (midi === song[step]) step = (step + 1) % song.length;
    mark();
  };
  key.addEventListener("pointerdown", press);
  key.addEventListener("click", (event) => { if (event.detail === 0) press(); });
  board.append(key);
}
mark();
