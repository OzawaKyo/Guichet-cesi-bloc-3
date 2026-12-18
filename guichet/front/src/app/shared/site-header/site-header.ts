import { Component, signal } from '@angular/core';
import { RouterLink, RouterLinkActive } from '@angular/router';

import { Icon } from '../icon/icon';

@Component({
  imports: [RouterLink, RouterLinkActive, Icon],
  selector: 'g-site-header',
  styleUrl: './site-header.scss',
  templateUrl: './site-header.html',
  host: { '(window:scroll)': 'onScroll()' },
})
export class SiteHeader {
  /** La barre se densifie dès qu'on fait défiler la page. */
  protected readonly scrolled = signal(false);

  protected onScroll(): void {
    this.scrolled.set(window.scrollY > 12);
  }
}
