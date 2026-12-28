// Where the friends and the three places sit on the wide map and the phone map
const CW=[[1595, 393], [1242, 691], [1132, 340], [1161, 591], [1412, 258]],CP=[[254, 168], [103, 296], [55, 145], [68, 253], [176, 110]],W=[[1790, 225], [1541, 622], [1444, 491]],P=[[338, 96], [231, 267], [189, 210]],BEND=[-.16,-.17,.1,.02,.16],BP=[-.16,-.3,.1,.02,.16];

const parts = (name) => [...document.querySelectorAll('[data-' + name + ']')];
const lines = parts('d'), pins = parts('fill'), sizes = parts('transform'), buttons = parts('place');
let at = { w: W[0], p: P[0] }, frame;

function line(a, b, bend) {
  const dx = b[0] - a[0], dy = b[1] - a[1], n = (v) => v.toFixed(1);
  return `M${a[0]} ${a[1]}C${n(a[0] + dx * .35 + dy * bend)} ${n(a[1] + dy * .35 - dx * bend)} ${n(a[0] + dx * .72 + dy * bend * .8)} ${n(a[1] + dy * .72 - dx * bend * .8)} ${n(b[0])} ${n(b[1])}`;
}

function draw() {
  for (const el of lines) {
    const i = Number(el.dataset.d[1]), wide = el.dataset.d[0] === 'w';
    el.setAttribute('d', wide ? line(CW[i], at.w, BEND[i]) : line(CP[i], at.p, BP[i]));
  }
}

function go(to) {
  cancelAnimationFrame(frame);
  buttons.forEach((el) => el.setAttribute('aria-pressed', String(Number(el.dataset.place) === to)));
  pins.forEach((el) => el.setAttribute('fill', Number(el.dataset.fill[1]) === to ? 'var(--trail)' : 'var(--pin)'));
  sizes.forEach((el) => el.setAttribute('transform', Number(el.dataset.transform[1]) === to ? 'scale(1.35)' : 'scale(.9)'));
  const from = at, end = { w: W[to], p: P[to] };
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) { at = end; draw(); return; }
  const start = performance.now(), mix = (a, b, k) => a.map((v, i) => v + (b[i] - v) * k);
  const step = (now) => {
    const t = Math.min(1, Math.max(0, (now - start) / 650)), k = 1 - Math.pow(1 - t, 3);
    at = { w: mix(from.w, end.w, k), p: mix(from.p, end.p, k) };
    draw();
    if (t < 1) frame = requestAnimationFrame(step);
  };
  frame = requestAnimationFrame(step);
}

buttons.forEach((el) => el.addEventListener('click', () => go(Number(el.dataset.place))));
