import { Component, computed, input } from '@angular/core';

import { EventCategory } from '../../core/catalogue.models';

interface Circle { kind: 'circle'; cx: number; cy: number; r: number; fill: string; stroke: string; sw: number; o: number }
interface PathShape { kind: 'path'; d: string; fill: string; stroke: string; sw: number; o: number }
interface Rect { kind: 'rect'; x: number; y: number; w: number; h: number; fill: string; o: number }
type Shape = Circle | PathShape | Rect;

const W = 400;
const H = 260;
const WHITE = '#f4f3f0';

/** Générateur pseudo-aléatoire déterministe (mulberry32) : même graine, même affiche. */
function random(seed: number): () => number {
  let a = (seed * 2654435761) >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const between = (rnd: () => number, min: number, max: number) => min + rnd() * (max - min);
const r1 = (n: number) => Math.round(n * 10) / 10;

/** Concert : ondes sonores concentriques autour d'un disque. */
function concert(rnd: () => number): Shape[] {
  const cx = between(rnd, 90, 310);
  const cy = between(rnd, 70, 190);
  const shapes: Shape[] = [];
  for (let r = 14, i = 0; r < 460; r += between(rnd, 9, 20), i++) {
    shapes.push({ kind: 'circle', cx, cy, r: r1(r), fill: 'none', stroke: WHITE, sw: i % 3 === 0 ? 2.6 : 0.8, o: r1(Math.max(0.08, 0.75 - r / 520) * 10) / 10 });
  }
  shapes.push({ kind: 'circle', cx, cy, r: 9, fill: WHITE, stroke: 'none', sw: 0, o: 0.95 });
  return shapes;
}

/** Festival : soleil couchant et rayons. */
function festival(rnd: () => number): Shape[] {
  const ox = between(rnd, 110, 290);
  const oy = H + 20;
  const rays = 26;
  const shapes: Shape[] = [];
  for (let i = 0; i < rays; i += 2) {
    const a1 = Math.PI + (i / rays) * Math.PI;
    const a2 = Math.PI + ((i + 1) / rays) * Math.PI;
    const d = `M${r1(ox)} ${oy} L${r1(ox + Math.cos(a1) * 700)} ${r1(oy + Math.sin(a1) * 700)} L${r1(ox + Math.cos(a2) * 700)} ${r1(oy + Math.sin(a2) * 700)}Z`;
    shapes.push({ kind: 'path', d, fill: WHITE, stroke: 'none', sw: 0, o: r1(between(rnd, 0.05, 0.16) * 100) / 100 });
  }
  for (let r = 120; r > 40; r -= 26) {
    shapes.push({ kind: 'circle', cx: r1(ox), cy: oy, r, fill: 'none', stroke: WHITE, sw: 1, o: 0.35 });
  }
  shapes.push({ kind: 'circle', cx: r1(ox), cy: oy, r: 46, fill: WHITE, stroke: 'none', sw: 0, o: 0.92 });
  return shapes;
}

/** Théâtre : rideaux plissés et poursuite lumineuse. */
function theatre(rnd: () => number): Shape[] {
  const shapes: Shape[] = [];
  const spot = between(rnd, 150, 250);
  shapes.push({ kind: 'path', d: `M${r1(spot - 12)} 0 L${r1(spot + 12)} 0 L${r1(spot + 110)} ${H} L${r1(spot - 110)} ${H}Z`, fill: WHITE, stroke: 'none', sw: 0, o: 0.1 });
  shapes.push({ kind: 'circle', cx: r1(spot), cy: H - 8, r: 70, fill: WHITE, stroke: 'none', sw: 0, o: 0.14 });
  const curtain = (from: number, to: number, side: 1 | -1) => {
    for (let x = from; side > 0 ? x < to : x > to; x += side * between(rnd, 9, 16)) {
      const sway = side * between(rnd, 10, 30);
      shapes.push({ kind: 'path', d: `M${r1(x)} -5 Q${r1(x + sway)} ${H / 2} ${r1(x)} ${H + 5}`, fill: 'none', stroke: WHITE, sw: between(rnd, 0.7, 2.4), o: 0.55 });
    }
  };
  curtain(-10, between(rnd, 90, 130), 1);
  curtain(W + 10, between(rnd, 270, 310), -1);
  shapes.push({ kind: 'path', d: `M0 0 L${W} 0 L${W} 22 Q${W / 2} 46 0 22Z`, fill: WHITE, stroke: 'none', sw: 0, o: 0.85 });
  return shapes;
}

/** Humour : trame de points (demi-teinte) qui s'éclaire vers un foyer. */
function humour(rnd: () => number): Shape[] {
  const fx = between(rnd, 60, 340);
  const fy = between(rnd, 40, 220);
  const shapes: Shape[] = [];
  const step = 17;
  for (let y = step / 2; y < H; y += step) {
    for (let x = step / 2 + ((y / step) % 2 ? step / 2 : 0); x < W; x += step) {
      const dist = Math.hypot(x - fx, y - fy);
      const r = Math.max(0, 7.2 * (1 - dist / 300));
      if (r > 0.6) shapes.push({ kind: 'circle', cx: r1(x), cy: r1(y), r: r1(r), fill: WHITE, stroke: 'none', sw: 0, o: 0.85 });
    }
  }
  return shapes;
}

/** Sport : couloirs de piste en diagonale. */
function sport(rnd: () => number): Shape[] {
  const shapes: Shape[] = [];
  const tilt = between(rnd, 110, 170);
  let lane = 0;
  for (let x = -tilt; x < W + tilt; x += 38, lane++) {
    shapes.push({ kind: 'path', d: `M${r1(x + tilt)} 0 L${r1(x)} ${H}`, fill: 'none', stroke: WHITE, sw: lane % 4 === 0 ? 5 : 1.4, o: lane % 4 === 0 ? 0.85 : 0.45 });
  }
  const y = between(rnd, 60, 200);
  shapes.push({ kind: 'rect', x: 0, y: r1(y), w: W, h: 3, fill: WHITE, o: 0.9 });
  shapes.push({ kind: 'rect', x: 0, y: r1(y + 9), w: W, h: 1, fill: WHITE, o: 0.5 });
  return shapes;
}

/** Conférence : quadrillage, quelques cellules pleines et une courbe montante. */
function conference(rnd: () => number): Shape[] {
  const shapes: Shape[] = [];
  const step = 26;
  let grid = '';
  for (let x = 0; x <= W; x += step) grid += `M${x} 0V${H}`;
  for (let y = 0; y <= H; y += step) grid += `M0 ${y}H${W}`;
  shapes.push({ kind: 'path', d: grid, fill: 'none', stroke: WHITE, sw: 0.6, o: 0.22 });
  for (let i = 0; i < 9; i++) {
    shapes.push({ kind: 'rect', x: Math.floor(rnd() * 15) * step, y: Math.floor(rnd() * 10) * step, w: step, h: step, fill: WHITE, o: r1(between(rnd, 0.15, 0.7) * 10) / 10 });
  }
  let d = `M0 ${H - 30}`;
  let y = H - 30;
  for (let x = step; x <= W; x += step) {
    y = Math.max(20, y - between(rnd, -12, 26));
    d += ` L${x} ${r1(y)}`;
  }
  shapes.push({ kind: 'path', d, fill: 'none', stroke: WHITE, sw: 3, o: 0.95 });
  return shapes;
}

const GENERATORS: Record<EventCategory, (rnd: () => number) => Shape[]> = {
  CONCERT: concert,
  FESTIVAL: festival,
  THEATRE: theatre,
  HUMOUR: humour,
  SPORT: sport,
  CONFERENCE: conference,
};

let uid = 0;

/**
 * Affiche générative en noir et blanc : chaque événement obtient un visuel unique
 * (motif propre à sa catégorie, varié par son identifiant), sans aucune image à héberger.
 */
@Component({
  selector: 'g-poster',
  host: { 'aria-hidden': 'true' },
  styles: `
    :host {
      position: relative;
      display: block;
      overflow: hidden;
      background: radial-gradient(120% 90% at 50% 0%, #202020 0%, #0b0b0b 70%);
      isolation: isolate;
    }

    svg {
      position: absolute;
      inset: 0;
      width: 100%;
      height: 100%;
      transform: scale(var(--poster-zoom, 1));
      transition: transform 1.2s var(--ease);
    }

    .word {
      position: absolute;
      left: 0.15em;
      bottom: -0.17em;
      z-index: 1;
      font-size: var(--poster-word, 4.6rem);
      font-weight: 900;
      line-height: 1;
      letter-spacing: -0.05em;
      text-transform: uppercase;
      white-space: nowrap;
      color: transparent;
      -webkit-text-stroke: 1.2px rgba(255, 255, 255, 0.55);
      transform: translateX(var(--poster-shift, 0));
      transition: transform 0.8s var(--ease);
    }

    .fade {
      position: absolute;
      inset: 0;
      background: linear-gradient(to top, rgba(7, 7, 7, 0.75), transparent 55%);
    }
  `,
  template: `
    <svg [attr.viewBox]="'0 0 ' + width + ' ' + height" preserveAspectRatio="xMidYMid slice">
      <defs>
        <filter [attr.id]="grainId" x="0" y="0" width="100%" height="100%">
          <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" stitchTiles="stitch" />
          <feColorMatrix type="saturate" values="0" />
          <feComponentTransfer>
            <feFuncA type="table" tableValues="0 0.16" />
          </feComponentTransfer>
        </filter>
      </defs>
      @for (r of rects(); track $index) {
        <rect [attr.x]="r.x" [attr.y]="r.y" [attr.width]="r.w" [attr.height]="r.h" [attr.fill]="r.fill" [attr.opacity]="r.o" />
      }
      @for (p of paths(); track $index) {
        <path [attr.d]="p.d" [attr.fill]="p.fill" [attr.stroke]="p.stroke" [attr.stroke-width]="p.sw" [attr.opacity]="p.o" />
      }
      @for (c of circles(); track $index) {
        <circle [attr.cx]="c.cx" [attr.cy]="c.cy" [attr.r]="c.r" [attr.fill]="c.fill" [attr.stroke]="c.stroke" [attr.stroke-width]="c.sw" [attr.opacity]="c.o" />
      }
      <rect width="100%" height="100%" [attr.filter]="'url(#' + grainId + ')'" />
    </svg>
    <div class="fade"></div>
    @if (word()) {
      <span class="word">{{ word() }}</span>
    }
  `,
})
export class Poster {
  /** Graine du motif (l'identifiant de l'événement). */
  readonly seed = input(1);
  readonly category = input<EventCategory | ''>('CONCERT');
  /** Grand mot en filigrane (le libellé de la catégorie). */
  readonly word = input<string>('');

  protected readonly width = W;
  protected readonly height = H;
  protected readonly grainId = `g-grain-${++uid}`;

  private readonly shapes = computed(() => {
    const generator = GENERATORS[this.category() || 'CONCERT'] ?? concert;
    return generator(random(this.seed() || 1));
  });

  // Rendu par couches : aplats, puis traits, puis cercles (disques et soleils au premier plan).
  protected readonly rects = computed(() => this.shapes().filter((s): s is Rect => s.kind === 'rect'));
  protected readonly paths = computed(() => this.shapes().filter((s): s is PathShape => s.kind === 'path'));
  protected readonly circles = computed(() => this.shapes().filter((s): s is Circle => s.kind === 'circle'));
}
