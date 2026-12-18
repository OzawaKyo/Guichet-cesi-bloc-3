import { Component, computed, input } from '@angular/core';

interface Bar {
  x: number;
  w: number;
}

/**
 * Code-barres décoratif dérivé de la référence (même référence, mêmes barres).
 * Ce n'est pas un code lisible par un scanner : la référence est affichée en clair à côté.
 */
@Component({
  selector: 'g-barcode',
  host: { 'aria-hidden': 'true' },
  styles: `
    :host {
      display: block;
    }

    svg {
      width: 100%;
      height: 100%;
    }
  `,
  template: `
    <svg [attr.viewBox]="'0 0 ' + width() + ' 40'" preserveAspectRatio="none">
      @for (bar of bars(); track $index) {
        <rect [attr.x]="bar.x" y="0" [attr.width]="bar.w" height="40" fill="currentColor" />
      }
    </svg>
  `,
})
export class Barcode {
  readonly value = input.required<string>();

  protected readonly bars = computed(() => {
    const bars: Bar[] = [];
    let x = 0;
    // Garde de début, puis 4 barres par caractère selon ses bits, puis garde de fin.
    const code = [0b1011, ...[...this.value()].map((c) => c.charCodeAt(0)), 0b1101];
    for (const n of code) {
      for (let bit = 0; bit < 4; bit++) {
        const w = (n >> bit) & 1 ? 2.4 : 1;
        bars.push({ x, w });
        x += w + ((n >> (bit + 4)) & 1 ? 2 : 1.2);
      }
    }
    return bars;
  });

  protected readonly width = computed(() => {
    const last = this.bars().at(-1);
    return last ? last.x + last.w : 0;
  });
}
