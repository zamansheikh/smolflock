// Everything here is decoration or convenience: the page works without it.

// ---- The right download first
const systems = { mac: 'Mac', windows: 'Windows', android: 'Android', linux: 'Linux' };
const agent = navigator.userAgent;
const system = /Android/.test(agent) ? 'android'
  : /iPhone|iPad|iPod/.test(agent) || (/Macintosh/.test(agent) && navigator.maxTouchPoints > 1) ? null
  : /Macintosh/.test(agent) ? 'mac'
  : /Windows/.test(agent) ? 'windows'
  : /Linux x86_64/.test(agent) ? 'linux' : null;
if (system) {
  const file = document.querySelector(`[data-system="${system}"]`);
  file.classList.add('yours');
  file.querySelector('.tile').insertAdjacentHTML('afterend', '<span class="tag accent">Your device</span>');
  const get = document.getElementById('get');
  get.href = file.href;
  get.querySelector('span').textContent = system === 'android' ? 'Get it on Google Play' : `Download for ${systems[system]}`;
}

// ---- The header: glass once the page moves, and a menu on small screens
const header = document.getElementById('top');
const menu = header.querySelector('.menu-button');
header.classList.add('has-menu');
menu.hidden = false;
function openMenu(open) {
  header.classList.toggle('open', open);
  menu.setAttribute('aria-expanded', open);
}
menu.addEventListener('click', () => openMenu(!header.classList.contains('open')));
for (const link of header.querySelectorAll('nav a')) link.addEventListener('click', () => openMenu(false));
addEventListener('keydown', (e) => { if (e.key === 'Escape') openMenu(false); });
const glass = () => header.classList.toggle('scrolled', scrollY > 24);
addEventListener('scroll', glass, { passive: true });
glass();

// ---- Where are you?
const stories = {
  home: ['Your phone finds your computer on the same Wi-Fi and asks it directly. Nothing leaves your home.',
    'Your phone connected to your computer.'],
  away: ['Your phone reaches your computer over the internet. A relay passes the message on, but it is locked: only your devices have the key.',
    'Your phone connected to your computer through a relay that cannot read anything.'],
  offline: ['No signal? The model on your phone answers by itself. The computer takes over again when you are back.',
    'Your phone answering by itself.'],
};
const map = document.getElementById('map');
for (const button of document.querySelectorAll('[data-place]:is(button)')) {
  button.addEventListener('click', () => {
    const place = button.dataset.place;
    for (const other of button.parentElement.children) other.setAttribute('aria-pressed', other === button);
    map.dataset.place = place;
    map.setAttribute('aria-label', stories[place][1]);
    document.getElementById('story').textContent = stories[place][0];
  });
}

// ---- Many small birds make one big one
const canvas = document.getElementById('flock');
const ctx = canvas.getContext('2d');
const nest = document.getElementById('nest');
const still = matchMedia('(prefers-reduced-motion: reduce)');
const ink = '#0f2233';

// The three birds of the logo: centre and size on its 512 grid, and colour.
const logo = [[142, 370, 116, '#ffb627'], [206, 306, 164, '#fff4dc'], [304, 208, 232, '#ff6b4a']];

// A bird: round on two sides, pointed at the beak and the tail.
function leaf(x, y, size) {
  const h = size / 2;
  ctx.beginPath();
  ctx.moveTo(x + h, y - h);
  ctx.lineTo(x + h, y);
  ctx.arc(x, y, h, 0, Math.PI / 2);
  ctx.lineTo(x - h, y + h);
  ctx.lineTo(x - h, y);
  ctx.arc(x, y, h, Math.PI, Math.PI * 1.5);
  ctx.closePath();
}
function inside([cx, cy, size], x, y, grow = 0) {
  const h = size / 2 + grow;
  const dx = x - cx, dy = y - cy;
  if (Math.abs(dx) > h || Math.abs(dy) > h) return false;
  // Round at the top left and the bottom right.
  return (dx < 0) === (dy > 0) || Math.hypot(dx, dy) <= h;
}

let birds = [];
let width, height, scale, left, top0, born = performance.now();
const mouse = { x: -1e4, y: -1e4 };

function plan() {
  const box = canvas.getBoundingClientRect();
  const ratio = Math.min(devicePixelRatio || 1, 2);
  width = box.width; height = box.height;
  canvas.width = width * ratio; canvas.height = height * ratio;
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
  const narrow = innerWidth <= 860;
  const place = nest.getBoundingClientRect();
  const size = Math.min(place.width * 0.9, place.height * (narrow ? 0.86 : 0.8), 540);
  scale = size / 336;
  left = place.left - box.left + (narrow ? (place.width - size) / 2 : place.width - size);
  top0 = place.top - box.top + (place.height - size) / 2;

  const grid = narrow ? 21 : 17;
  const homes = [];
  for (let gy = 92; gy < 430; gy += grid) {
    for (let gx = 84; gx < 422; gx += grid) {
      // The bird in front covers the ones behind, with a gap as in the logo.
      let part = -1;
      for (let i = 2; i >= 0; i--) {
        if (inside(logo[i], gx, gy, -grid * 0.36)) { part = i; break; }
        if (inside(logo[i], gx, gy, 9)) break;
      }
      if (part < 0) continue;
      const [cx, cy, s] = logo[part];
      let color = logo[part][3];
      if (part === 2) {
        const h = s / 2;
        if ((gx - cx) - (gy - cy) > h * 1.42) color = '#ffb627'; // The beak.
        if (Math.hypot(gx - (cx + h * 0.2), gy - (cy - h * 0.2)) < h * 0.17) continue; // The eye.
      }
      homes.push([gx, gy, color]);
    }
  }
  birds = homes.map(([gx, gy, color], i) => {
    const old = birds[i];
    const x = left + (gx - 84) * scale, y = top0 + (gy - 92) * scale;
    const far = (gx + (512 - gy)) / 800;
    return {
      // From below on the left, outside the picture.
      x: old ? old.x : -50 - Math.random() * width * 0.35,
      y: old ? old.y : height * (0.6 + Math.random() * 0.6),
      vx: old ? old.vx : 0, vy: old ? old.vy : 0,
      homeX: x, homeY: y, color,
      size: grid * scale * (0.74 + Math.random() * 0.16),
      wait: (1 - far) * 900 + Math.random() * 900,
      phase: Math.random() * 6.28,
    };
  });
}

function draw() {
  ctx.clearRect(0, 0, width, height);
  for (const b of birds) {
    const tilt = Math.atan2(b.vy, b.vx) + Math.PI / 4;
    const speed = Math.hypot(b.vx, b.vy);
    ctx.save();
    ctx.translate(b.x, b.y);
    if (speed > 0.6) ctx.rotate(tilt * Math.min(1, (speed - 0.6) / 3));
    leaf(0, 0, b.size);
    ctx.fillStyle = b.color;
    ctx.fill();
    ctx.beginPath();
    ctx.arc(b.size * 0.14, -b.size * 0.14, b.size * 0.075, 0, 7);
    ctx.fillStyle = ink;
    ctx.fill();
    ctx.restore();
  }
}

// One step of 1/60 s.
function step(now) {
  const age = now - born;
  for (const b of birds) {
    if (age < b.wait) continue;
    const wave = Math.sin(now / 900 + (b.homeX + b.homeY) / 130) * 3.2;
    let ax = (b.homeX + wave - b.x) * 0.0042, ay = (b.homeY - wave - b.y) * 0.0042;
    const pull = Math.hypot(ax, ay);
    if (pull > 0.85) { ax *= 0.85 / pull; ay *= 0.85 / pull; }
    if (age < b.wait + 2400) { // Not in a straight line.
      ax += Math.cos(now / 260 + b.phase) * 0.13; ay += Math.sin(now / 310 + b.phase) * 0.18;
    }
    const dx = b.x - mouse.x, dy = b.y - mouse.y, d = Math.hypot(dx, dy);
    if (d < 90) { const push = (1 - d / 90) * 1.7; ax += dx / (d || 1) * push; ay += dy / (d || 1) * push; }
    b.vx = (b.vx + ax) * 0.915; b.vy = (b.vy + ay) * 0.915;
    b.x += b.vx; b.y += b.vy;
  }
}

const frame = 1000 / 60;
let running = false, last = 0;
function fly(now) {
  if (!running) return;
  // Slow devices draw less often, but the birds fly just as fast.
  if (now - last > 1000) last = now - 1000;
  for (; last + frame <= now; last += frame) step(last + frame);
  draw();
  requestAnimationFrame(fly);
}

function start() {
  if (running || still.matches || document.hidden) return;
  running = true; last = performance.now();
  requestAnimationFrame(fly);
}
function rest() { running = false; }
function settle() {
  for (const b of birds) { b.x = b.homeX; b.y = b.homeY; b.vx = b.vy = 0; }
  draw();
}

plan();
if (still.matches) settle();
// Only fly while somebody can see it.
new IntersectionObserver(([entry]) => (entry.isIntersecting ? start() : rest())).observe(canvas);
document.addEventListener('visibilitychange', () => (document.hidden ? rest() : start()));
still.addEventListener('change', () => (still.matches ? (rest(), settle()) : start()));
let resizing;
new ResizeObserver(() => { clearTimeout(resizing); resizing = setTimeout(() => { plan(); if (still.matches) settle(); }, 80); }).observe(canvas);
addEventListener('pointermove', (e) => {
  const box = canvas.getBoundingClientRect();
  mouse.x = e.clientX - box.left; mouse.y = e.clientY - box.top;
}, { passive: true });
addEventListener('pointerleave', () => { mouse.x = -1e4; });
