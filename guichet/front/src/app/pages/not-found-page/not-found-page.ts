import { Component } from '@angular/core';
import { RouterLink } from '@angular/router';

import { Icon } from '../../shared/icon/icon';

/** 404 : un billet « déchiré » et un retour vers la programmation. */
@Component({
  imports: [RouterLink, Icon],
  selector: 'g-not-found-page',
  template: `
    <section class="lost">
      <div class="ticket" aria-hidden="true">
        <span class="half left">4</span>
        <span class="half right">04</span>
      </div>
      <p class="eyebrow">Page introuvable</p>
      <h1 class="display">Cette porte <span class="outline-text">n'existe pas</span></h1>
      <p class="muted">Le lien est peut-être ancien, ou l'événement a quitté l'affiche.</p>
      <div class="actions">
        <a class="btn btn-primary btn-lg" routerLink="/">
          <g-icon name="sparkle" [size]="18" />
          Voir la programmation
        </a>
        <a class="btn" routerLink="/reservations">
          <g-icon name="ticket" [size]="18" />
          Mes billets
        </a>
      </div>
    </section>
  `,
  styles: `
    .lost {
      display: grid;
      justify-items: center;
      gap: 1rem;
      padding-block: clamp(3rem, 10vw, 6rem);
      text-align: center;

      h1 {
        font-size: clamp(2.4rem, 7vw, 4.5rem);
        max-width: 14ch;
      }

      p {
        margin: 0;
      }
    }

    .ticket {
      display: flex;
      margin-bottom: 1.5rem;
      font-size: clamp(4rem, 16vw, 9rem);
      font-weight: 900;
      letter-spacing: -0.05em;
      line-height: 1;
    }

    .half {
      padding: 0.15em 0.3em;
      background: var(--paper);
      color: var(--ink);
    }

    .left {
      border-radius: 24px 0 0 24px;
      clip-path: polygon(0 0, 100% 0, 88% 14%, 100% 30%, 86% 46%, 100% 62%, 88% 78%, 100% 100%, 0 100%);
      rotate: -6deg;
      translate: -0.1em 0.05em;
    }

    .right {
      border-radius: 0 24px 24px 0;
      clip-path: polygon(0 0, 100% 0, 100% 100%, 0 100%, 12% 78%, 0 62%, 14% 46%, 0 30%, 12% 14%);
      rotate: 4deg;
      translate: 0.1em -0.05em;
    }

    .actions {
      display: flex;
      flex-wrap: wrap;
      justify-content: center;
      gap: 0.75rem;
      margin-top: 1rem;
    }
  `,
})
export class NotFoundPage {}
