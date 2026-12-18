import { Component, input } from '@angular/core';

export type IconName =
  | 'search'
  | 'calendar'
  | 'pin'
  | 'clock'
  | 'ticket'
  | 'arrow-left'
  | 'arrow-right'
  | 'arrow-up-right'
  | 'plus'
  | 'minus'
  | 'check'
  | 'x'
  | 'user'
  | 'mail'
  | 'users'
  | 'edit'
  | 'trash'
  | 'lock'
  | 'shield'
  | 'alert'
  | 'refresh'
  | 'sparkle'
  | 'filter'
  | 'CONCERT'
  | 'FESTIVAL'
  | 'THEATRE'
  | 'HUMOUR'
  | 'SPORT'
  | 'CONFERENCE';

/**
 * Icône SVG en trait (24 × 24), décorative par défaut : le texte voisin porte le sens.
 * Les noms de catégories (CONCERT, FESTIVAL…) donnent le pictogramme de la catégorie.
 */
@Component({
  selector: 'g-icon',
  host: {
    'aria-hidden': 'true',
    '[style.width.px]': 'size()',
    '[style.height.px]': 'size()',
  },
  styles: `
    :host {
      display: inline-grid;
      flex: none;
      place-items: center;
    }

    svg {
      width: 100%;
      height: 100%;
    }
  `,
  template: `
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      [attr.stroke-width]="stroke()"
      stroke-linecap="round"
      stroke-linejoin="round"
    >
      @switch (name()) {
        @case ('search') {
          <circle cx="11" cy="11" r="7" />
          <path d="m20.5 20.5-4.3-4.3" />
        }
        @case ('calendar') {
          <rect x="3" y="4.5" width="18" height="16.5" rx="2.5" />
          <path d="M3 9.5h18M8 2.5v4M16 2.5v4" />
        }
        @case ('pin') {
          <path d="M12 21.5s7-6.1 7-11.8a7 7 0 1 0-14 0c0 5.7 7 11.8 7 11.8z" />
          <circle cx="12" cy="9.7" r="2.6" />
        }
        @case ('clock') {
          <circle cx="12" cy="12" r="9" />
          <path d="M12 7v5l3.2 2" />
        }
        @case ('ticket') {
          <path d="M3 7.5A1.5 1.5 0 0 1 4.5 6h15A1.5 1.5 0 0 1 21 7.5V10a2 2 0 0 0 0 4v2.5a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 16.5V14a2 2 0 0 0 0-4z" />
          <path d="M14.5 6.5v1.5M14.5 11.2v1.6M14.5 16v1.5" />
        }
        @case ('arrow-left') {
          <path d="M19 12H5m6.5 6.5L5 12l6.5-6.5" />
        }
        @case ('arrow-right') {
          <path d="M5 12h14m-6.5 6.5L19 12l-6.5-6.5" />
        }
        @case ('arrow-up-right') {
          <path d="M7 17 17 7M8.5 7H17v8.5" />
        }
        @case ('plus') {
          <path d="M12 5v14M5 12h14" />
        }
        @case ('minus') {
          <path d="M5 12h14" />
        }
        @case ('check') {
          <path d="m4.5 12.5 5 5 10-11" />
        }
        @case ('x') {
          <path d="M18 6 6 18M6 6l12 12" />
        }
        @case ('user') {
          <circle cx="12" cy="8" r="4" />
          <path d="M4 21a8 8 0 0 1 16 0" />
        }
        @case ('mail') {
          <rect x="3" y="5" width="18" height="14" rx="2.5" />
          <path d="m3.5 7 8.5 6 8.5-6" />
        }
        @case ('users') {
          <circle cx="9" cy="8" r="3.5" />
          <path d="M2.5 20a6.5 6.5 0 0 1 13 0M16 4.6a3.5 3.5 0 0 1 0 6.8M18 14.2a6.5 6.5 0 0 1 3.5 5.8" />
        }
        @case ('edit') {
          <path d="M4 20h4L19.5 8.5a2.8 2.8 0 0 0-4-4L4 16z" />
          <path d="m13.5 6.5 4 4" />
        }
        @case ('trash') {
          <path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3" />
        }
        @case ('lock') {
          <rect x="5" y="11" width="14" height="10" rx="2.5" />
          <path d="M8 11V7.5a4 4 0 0 1 8 0V11" />
        }
        @case ('shield') {
          <path d="M12 3 20 6v6c0 4.8-3.4 8-8 9-4.6-1-8-4.2-8-9V6z" />
          <path d="m9 12 2 2 4-4" />
        }
        @case ('alert') {
          <circle cx="12" cy="12" r="9" />
          <path d="M12 7.5v5.5M12 16.5h.01" />
        }
        @case ('refresh') {
          <path d="M20 12a8 8 0 1 1-2.4-5.7M20 4v5h-5" />
        }
        @case ('sparkle') {
          <path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9zM19 16l.7 1.8 1.8.7-1.8.7L19 21l-.7-1.8-1.8-.7 1.8-.7z" />
        }
        @case ('filter') {
          <path d="M4 6h16M7 12h10M10 18h4" />
        }
        @case ('CONCERT') {
          <path d="M9 18V5.5l11-2V16" />
          <circle cx="6.5" cy="18" r="2.5" />
          <circle cx="17.5" cy="16" r="2.5" />
        }
        @case ('FESTIVAL') {
          <path d="M3 20 12 4l9 16M12 4v16M8 20l4-7 4 7" />
        }
        @case ('THEATRE') {
          <path d="M4 4h16v6.5a8 8 0 0 1-16 0z" />
          <path d="M9 9h.01M15 9h.01M9 13.5a3.5 3.5 0 0 0 6 0" />
        }
        @case ('HUMOUR') {
          <circle cx="12" cy="12" r="9" />
          <path d="M8 13.5s1.5 2.5 4 2.5 4-2.5 4-2.5M9 9.5h.01M15 9.5h.01" />
        }
        @case ('SPORT') {
          <path d="M8 21h8M12 17v4M7 4h10v5a5 5 0 0 1-10 0zM17 5.5h3V7a3 3 0 0 1-3 3M7 5.5H4V7a3 3 0 0 0 3 3" />
        }
        @case ('CONFERENCE') {
          <rect x="9" y="3" width="6" height="11" rx="3" />
          <path d="M5 11a7 7 0 0 0 14 0M12 18v3" />
        }
      }
    </svg>
  `,
})
export class Icon {
  readonly name = input.required<IconName>();
  readonly size = input(18);
  readonly stroke = input(1.8);
}
