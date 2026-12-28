// Copyright 2026 The Chromium Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Grand-Désert — Nouvel onglet « Nouvelle exploration ».
// Scène d'accueil animée (canvas 2D), dans l'esprit de grand-desert.ch :
// ciel dégradé, étoiles qui scintillent ET dérivent, aurores qui ondulent,
// astre bas qui se lève entre les pics, crêtes alpines générées aléatoirement
// (jamais la même montagne) et grille « désert » en perspective.
//
// Plusieurs AMBIANCES sont tirées au sort à chaque ouverture d'onglet
// (« diverses et qui changent ») ; le terrain est régénéré à chaque fois.
// Respecte prefers-reduced-motion (rendu statique, pas d'animation) et se met
// en pause quand l'onglet est caché. Décoratif, derrière le contenu.
//
// La première image reste fixe DELAI_ANIMATION : Chromium attend le repos de la
// page avant ses tâches de fond, dont l'installation des extensions. Une machine
// trop lente pour animer la scène garde l'image fixe.
const DELAI_ANIMATION = 2500;       // ms
const IMAGES_MESUREES = 24;
const DUREE_MAX_IMAGE = 60;         // ms en moyenne

interface SkyStop {
  at: number;
  col: string;
}

interface Ambiance {
  nom: string;
  sky: SkyStop[];
  auroraA: string;        // "r,g,b" de la première nappe d'aurore
  auroraB: string;        // "r,g,b" de la seconde nappe
  auroraBoost: number;    // intensité (1 = normal)
  starNear: string;       // hex, étoiles proches (brillantes)
  starFar: string;        // hex, étoiles lointaines
  sun: [string, string, string]; // disque dégradé (haut -> bas)
  sunHalo: string;        // "r,g,b" du halo
  sunScan: string;        // hex des scanlines du disque
  ridge: [string, string, string]; // couleurs des 3 couches de montagnes
  snow: string;           // "r,g,b" de la neige de crête
  glow: string;           // "r,g,b" du liseré glacier
  grid: string;           // "r,g,b" de la grille désert
}

interface Star {
  x: number;
  y: number;
  r: number;
  tw: number;
  sp: number;
  depth: number;
  drift: number;
}

interface RidgeGeom {
  base: number;
  amp: number;
  rough: number;
  res: number;
  depth: number;
  glowA: number;
  snowF: number;
}

interface Ridge {
  geom: RidgeGeom;
  col: string;
  field: number[];
  phase: number;
}

// Géométrie des 3 couches (identique à toutes les ambiances) ; seules les
// couleurs changent. nearer = plus haute, plus dentelée, plus enneigée.
const RIDGE_GEOM: RidgeGeom[] = [
  {base: 0.60, amp: 0.105, rough: 0.60, res: 48, depth: 0.12, glowA: 0.10, snowF: 0},
  {base: 0.70, amp: 0.155, rough: 0.55, res: 80, depth: 0.26, glowA: 0.18, snowF: 0.35},
  {base: 0.80, amp: 0.215, rough: 0.50, res: 128, depth: 0.46, glowA: 0.32, snowF: 0.70},
];

const AMBIANCES: Ambiance[] = [
  {
    nom: 'nuit',
    sky: [
      {at: 0, col: '#05080E'}, {at: 0.4, col: '#091522'},
      {at: 0.72, col: '#0C1D30'}, {at: 1, col: '#0A1826'},
    ],
    auroraA: '67,138,184', auroraB: '139,185,215', auroraBoost: 1,
    starNear: '#DCE7EF', starFar: '#8BB9D7',
    sun: ['#A8C6DC', '#6D9BBE', '#2E6A95'], sunHalo: '67,138,184', sunScan: '#091522',
    ridge: ['#0C2036', '#133253', '#1C4567'],
    snow: '230,240,248', glow: '139,185,215', grid: '67,138,184',
  },
  {
    nom: 'aube',
    sky: [
      {at: 0, col: '#0B1022'}, {at: 0.4, col: '#1E2545'},
      {at: 0.74, col: '#5A4A68'}, {at: 1, col: '#C98A6A'},
    ],
    auroraA: '240,170,150', auroraB: '255,214,186', auroraBoost: 1.1,
    starNear: '#FBE9DC', starFar: '#C9B3C6',
    sun: ['#FFE3C2', '#FFB27A', '#E8795A'], sunHalo: '255,170,120', sunScan: '#2A1420',
    ridge: ['#241B33', '#3A2C4A', '#53415F'],
    snow: '255,236,224', glow: '255,200,170', grid: '230,150,120',
  },
  {
    nom: 'synthwave',
    sky: [
      {at: 0, col: '#120826'}, {at: 0.42, col: '#3A0E53'},
      {at: 0.78, col: '#8E2A6E'}, {at: 1, col: '#F26B5E'},
    ],
    auroraA: '233,70,150', auroraB: '90,220,230', auroraBoost: 1.25,
    starNear: '#FFE2F2', starFar: '#9A6FD0',
    sun: ['#FFD36A', '#FF6EC7', '#B02A8A'], sunHalo: '255,70,170', sunScan: '#2A0A2A',
    ridge: ['#1A0A2E', '#2E0F3F', '#431452'],
    snow: '255,220,245', glow: '255,90,200', grid: '255,70,180',
  },
  {
    nom: 'aurore',
    sky: [
      {at: 0, col: '#02060A'}, {at: 0.4, col: '#04121A'},
      {at: 0.72, col: '#06202A'}, {at: 1, col: '#071E22'},
    ],
    auroraA: '70,220,150', auroraB: '120,230,210', auroraBoost: 2.2,
    starNear: '#EAF6FF', starFar: '#8FD8C8',
    sun: ['#D9E8E6', '#9FC4BE', '#5E8A82'], sunHalo: '90,200,160', sunScan: '#06161A',
    ridge: ['#06141A', '#0B2028', '#123038'],
    snow: '224,245,240', glow: '120,230,200', grid: '70,210,160',
  },
  {
    nom: 'brume',
    sky: [
      {at: 0, col: '#0E2233'}, {at: 0.4, col: '#1C3B51'},
      {at: 0.72, col: '#355C72'}, {at: 1, col: '#5B8299'},
    ],
    auroraA: '180,210,230', auroraB: '220,235,245', auroraBoost: 0.9,
    starNear: '#FFFFFF', starFar: '#AEC8DA',
    sun: ['#EAF2F8', '#C3D8E6', '#8FB2C8'], sunHalo: '200,225,240', sunScan: '#20323F',
    ridge: ['#20394A', '#305164', '#456B80'],
    snow: '255,255,255', glow: '200,225,240', grid: '150,185,210',
  },
];

function main(): void {
  const canvas = document.getElementById('gd-sky') as HTMLCanvasElement | null;
  if (!canvas) {
    return;
  }
  const ctx = canvas.getContext('2d');
  if (!ctx) {
    return;
  }

  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const amb = AMBIANCES[Math.floor(Math.random() * AMBIANCES.length)]!;

  let W = 0;
  let H = 0;
  let DPR = 1;
  let raf = 0;
  let animer = false;               // vrai après DELAI_ANIMATION, faux si trop lent
  let horloge = 0;                  // temps de la scène, en secondes
  let precedent = 0;
  let mesures = 0;
  let cumul = 0;
  let horizon = 0;
  let stars: Star[] = [];
  let ridges: Ridge[] = [];
  const ptr = {x: 0.5, y: 0.5, tx: 0.5, ty: 0.5};

  function rnd(a: number, b: number): number {
    return a + Math.random() * (b - a);
  }

  function buildStars(): void {
    stars = [];
    const n = Math.max(40, Math.round((W * H) / 7000));
    for (let i = 0; i < n; i++) {
      stars.push({
        x: Math.random() * W,
        y: Math.random() * (horizon * 0.98),
        r: rnd(0.2, 1.5),
        tw: Math.random() * Math.PI * 2,
        sp: rnd(0.4, 1.8),
        depth: Math.random(),
        drift: rnd(2, 10),
      });
    }
  }

  // Champ fractal (déplacement du point-milieu) -> arêtes vives, pics dentelés.
  function fractalField(minPts: number, rough: number): number[] {
    let size = 2;
    while (size < minPts) {
      size <<= 1;
    }
    size += 1;
    const h: number[] = new Array(size);
    h[0] = rnd(0.12, 0.5);
    h[size - 1] = rnd(0.12, 0.5);
    let step = size - 1;
    let scale = 1.0;
    while (step > 1) {
      const half = step >> 1;
      for (let i = half; i < size; i += step) {
        h[i] = (h[i - half]! + h[i + half]!) / 2 + (Math.random() * 2 - 1) * scale;
      }
      step = half;
      scale *= rough;
    }
    let mn = Infinity;
    let mx = -Infinity;
    for (let i = 0; i < size; i++) {
      if (h[i]! < mn) {
        mn = h[i]!;
      }
      if (h[i]! > mx) {
        mx = h[i]!;
      }
    }
    for (let i = 0; i < size; i++) {
      const v = (h[i]! - mn) / (mx - mn + 1e-6);
      h[i] = Math.pow(v, 1.12); // accentue les sommets pointus
    }
    return h;
  }

  function buildRidges(): void {
    ridges = [];
    for (let li = 0; li < RIDGE_GEOM.length; li++) {
      const geom = RIDGE_GEOM[li]!;
      ridges.push({
        geom,
        col: amb.ridge[li as 0 | 1 | 2],
        field: fractalField(geom.res, geom.rough),
        phase: Math.random() * 6.28,
      });
    }
  }

  function resize(): void {
    DPR = Math.min(window.devicePixelRatio || 1, 2);
    W = canvas!.clientWidth || window.innerWidth;
    H = canvas!.clientHeight || window.innerHeight;
    horizon = H * 0.84;
    canvas!.width = Math.round(W * DPR);
    canvas!.height = Math.round(H * DPR);
    ctx!.setTransform(DPR, 0, 0, DPR, 0, 0);
    buildStars();
    buildRidges();
  }

  function ridgeY(geom: RidgeGeom, field: number[], x: number, bob: number): number {
    const span = (W + 240);
    const rel = (x + 120) / span * (field.length - 1);
    let i = Math.floor(rel);
    const f = rel - i;
    i = Math.max(0, Math.min(field.length - 2, i));
    const h = field[i]! + (field[i + 1]! - field[i]!) * f;
    return horizon - (H * geom.amp) * h - (horizon * (geom.base - 0.60)) - bob;
  }

  function fieldAt(field: number[], x: number): number {
    const span = (W + 240);
    const rel = (x + 120) / span * (field.length - 1);
    const i = Math.max(0, Math.min(field.length - 1, Math.round(rel)));
    return field[i]!;
  }

  function drawSun(): void {
    const cx = W * 0.5 + (ptr.x - 0.5) * 20;
    const cy = horizon - H * 0.035;
    const R = Math.min(W, H) * 0.145;
    const halo = ctx!.createRadialGradient(cx, cy, 0, cx, cy, R * 3.0);
    halo.addColorStop(0, 'rgba(' + amb.sunHalo + ',0.20)');
    halo.addColorStop(0.4, 'rgba(' + amb.sunHalo + ',0.06)');
    halo.addColorStop(1, 'rgba(' + amb.sunHalo + ',0)');
    ctx!.fillStyle = halo;
    ctx!.fillRect(0, 0, W, horizon + 4);
    const disc = ctx!.createLinearGradient(cx, cy - R, cx, cy + R);
    disc.addColorStop(0, amb.sun[0]);
    disc.addColorStop(0.5, amb.sun[1]);
    disc.addColorStop(1, amb.sun[2]);
    ctx!.save();
    ctx!.globalAlpha = 0.92;
    ctx!.beginPath();
    ctx!.arc(cx, cy, R, 0, 6.2832);
    ctx!.closePath();
    ctx!.clip();
    ctx!.fillStyle = disc;
    ctx!.fillRect(cx - R, cy - R, R * 2, R * 2);
    ctx!.fillStyle = amb.sunScan;
    const gap = Math.max(3, R * 0.11);
    for (let y = cy; y < cy + R; y += gap) {
      const hgt = (y - cy) / R * gap * 0.9 + 1.2;
      ctx!.fillRect(cx - R, y, R * 2, hgt);
    }
    ctx!.restore();
    ctx!.globalAlpha = 1;
  }

  function drawStars(t: number): void {
    for (let i = 0; i < stars.length; i++) {
      const s = stars[i]!;
      const a = 0.25 + 0.55 * (0.5 + 0.5 * Math.sin(t * s.sp + s.tw));
      const px = s.x + (ptr.x - 0.5) * 36 * s.depth;
      let py = s.y + (ptr.y - 0.5) * 22 * s.depth - (reduce ? 0 : (t * s.drift * s.depth));
      py = ((py % horizon) + horizon) % horizon;
      ctx!.globalAlpha = a;
      ctx!.fillStyle = s.depth > 0.62 ? amb.starNear : amb.starFar;
      ctx!.beginPath();
      ctx!.arc(px, py, s.r, 0, 6.2832);
      ctx!.fill();
    }
    ctx!.globalAlpha = 1;
  }

  function drawRidges(t: number): void {
    for (let li = 0; li < ridges.length; li++) {
      const r = ridges[li]!;
      const geom = r.geom;
      const off = (ptr.x - 0.5) * 60 * geom.depth;
      const bob = reduce ? 0 : Math.sin(t * 0.2 + r.phase) * (H * 0.004);
      const step = Math.max(4, W / 240);
      let x: number;
      let yy: number;
      ctx!.beginPath();
      ctx!.moveTo(-120 + off, H);
      for (x = -120; x <= W + 120; x += step) {
        ctx!.lineTo(x + off, ridgeY(geom, r.field, x, bob));
      }
      ctx!.lineTo(W + 120 + off, H);
      ctx!.closePath();
      ctx!.fillStyle = r.col;
      ctx!.fill();
      let pX: number | null = null;
      let pY = 0;
      for (x = -120; x <= W + 120; x += step) {
        yy = ridgeY(geom, r.field, x, bob);
        if (pX !== null) {
          const hv = fieldAt(r.field, (x + pX) / 2);
          ctx!.beginPath();
          ctx!.moveTo(pX + off, pY);
          ctx!.lineTo(x + off, yy);
          if (geom.snowF && hv > 0.60) {
            ctx!.strokeStyle =
                'rgba(' + amb.snow + ',' + (Math.min(0.9, (hv - 0.60) * 2.6) * geom.snowF) + ')';
            ctx!.lineWidth = 2.4;
          } else {
            ctx!.strokeStyle = 'rgba(' + amb.glow + ',' + geom.glowA + ')';
            ctx!.lineWidth = 1.2;
          }
          ctx!.stroke();
        }
        pX = x;
        pY = yy;
      }
    }
  }

  function drawGrid(t: number): void {
    const cx = W * 0.5 + (ptr.x - 0.5) * 20;
    const top = horizon;
    const bot = H;
    ctx!.save();
    ctx!.strokeStyle = 'rgba(' + amb.grid + ',0.22)';
    ctx!.lineWidth = 1;
    const cols = 14;
    for (let i = -cols; i <= cols; i++) {
      const fx = cx + (i / cols) * W * 1.1;
      ctx!.beginPath();
      ctx!.moveTo(cx + (i / cols) * 24, top);
      ctx!.lineTo(fx, bot);
      ctx!.stroke();
    }
    const scroll = reduce ? 0 : (t * 0.35) % 1;
    for (let j = 0; j < 16; j++) {
      const p = (j + scroll) / 16;
      const y = top + (bot - top) * (p * p);
      ctx!.globalAlpha = 0.07 + 0.22 * p;
      ctx!.beginPath();
      ctx!.moveTo(0, y);
      ctx!.lineTo(W, y);
      ctx!.stroke();
    }
    ctx!.globalAlpha = 1;
    ctx!.restore();
  }

  function paint(now: number): void {
    raf = 0;
    const ecart = precedent ? now - precedent : 0;
    precedent = animer ? now : 0;
    horloge += Math.min(ecart, 100) / 1000;
    const t = horloge;
    ptr.x += (ptr.tx - ptr.x) * 0.045;
    ptr.y += (ptr.ty - ptr.y) * 0.045;

    const sky = ctx!.createLinearGradient(0, 0, 0, H);
    for (let i = 0; i < amb.sky.length; i++) {
      sky.addColorStop(amb.sky[i]!.at, amb.sky[i]!.col);
    }
    ctx!.fillStyle = sky;
    ctx!.fillRect(0, 0, W, H);

    const bst = amb.auroraBoost;
    const ax = W * (0.5 + 0.1 * Math.sin(t * 0.14)) + (ptr.x - 0.5) * 50;
    const ar = Math.max(W, H) * 0.7;
    const g1 = ctx!.createRadialGradient(ax, H * 0.3, 0, ax, H * 0.3, ar);
    g1.addColorStop(0, 'rgba(' + amb.auroraA + ',' + (0.20 * bst) + ')');
    g1.addColorStop(0.5, 'rgba(' + amb.auroraA + ',' + (0.05 * bst) + ')');
    g1.addColorStop(1, 'rgba(' + amb.auroraA + ',0)');
    ctx!.fillStyle = g1;
    ctx!.fillRect(0, 0, W, H);
    const bx = W * (0.5 + 0.22 * Math.cos(t * 0.1));
    const g2 = ctx!.createRadialGradient(bx, H * 0.18, 0, bx, H * 0.18, ar * 0.8);
    g2.addColorStop(0, 'rgba(' + amb.auroraB + ',' + (0.12 * bst) + ')');
    g2.addColorStop(1, 'rgba(' + amb.auroraB + ',0)');
    ctx!.fillStyle = g2;
    ctx!.fillRect(0, 0, W, H);

    drawStars(t);
    drawSun();
    drawRidges(t);
    drawGrid(t);

    if (ecart && mesures < IMAGES_MESUREES) {
      cumul += ecart;
      mesures++;
      if (mesures === IMAGES_MESUREES && cumul / mesures > DUREE_MAX_IMAGE) {
        animer = false;
      }
    }
    if (animer) {
      startLoop();
    }
  }

  function startLoop(): void {
    if (!raf) {
      raf = requestAnimationFrame(paint);
    }
  }
  function stopLoop(): void {
    if (raf) {
      cancelAnimationFrame(raf);
      raf = 0;
    }
    precedent = 0;
  }

  window.addEventListener('resize', () => {
    resize();
    startLoop();
  }, {passive: true});

  window.addEventListener('pointermove', (e: PointerEvent) => {
    ptr.tx = e.clientX / window.innerWidth;
    ptr.ty = e.clientY / window.innerHeight;
  }, {passive: true});

  document.addEventListener('visibilitychange', () => {
    if (document.hidden) {
      stopLoop();
    } else if (animer) {
      startLoop();
    }
  });

  resize();
  startLoop();
  if (!reduce) {
    setTimeout(() => {
      animer = true;
      if (!document.hidden) {
        startLoop();
      }
    }, DELAI_ANIMATION);
  }
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', main);
} else {
  main();
}

export {};
