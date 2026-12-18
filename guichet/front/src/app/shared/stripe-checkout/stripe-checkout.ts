import { HttpErrorResponse } from '@angular/common/http';
import { Component, DestroyRef, ElementRef, OnInit, inject, input, output, signal, viewChild } from '@angular/core';
import { firstValueFrom } from 'rxjs';
import type { StripeEmbeddedCheckout } from '@stripe/stripe-js';

import { PaymentApi, paymentErrorMessage } from '../../core/payment-api';
import { Icon } from '../icon/icon';

type State = 'loading' | 'ready' | 'error';

/**
 * Formulaire Stripe Checkout affiché dans la page (iframe Stripe, mode « embedded ») :
 * le client paie sans quitter le site. Les données de carte ne passent jamais par
 * Guichet, seulement par l'iframe servie par Stripe.
 */
@Component({
  selector: 'g-stripe-checkout',
  imports: [Icon],
  template: `
    <div class="frame" [class.ready]="state() === 'ready'" [class.failed]="state() === 'error'">
      @if (state() === 'loading') {
        <div class="loading" role="status">
          <span class="spinner" aria-hidden="true"></span>
          Chargement du paiement sécurisé…
        </div>
      }
      @if (state() === 'error') {
        <div class="notice is-error" role="alert">
          <g-icon name="alert" [size]="18" />
          <span>{{ error() }}</span>
          <button type="button" class="btn" (click)="retry()">
            <g-icon name="refresh" [size]="14" />
            Réessayer
          </button>
        </div>
      }
      <div #mount class="mount" aria-label="Formulaire de paiement Stripe"></div>
    </div>
  `,
  styles: `
    :host {
      display: block;
    }

    .frame {
      position: relative;
      min-height: 160px;
      border-radius: var(--radius-lg);
      background: var(--bg-raised);
      border: 1px solid var(--glass-border);
      overflow: hidden;
      animation: reveal 0.5s var(--ease) both;
    }

    .failed {
      min-height: 0;
    }

    .mount {
      opacity: 0;
      transition: opacity 0.4s var(--ease);
    }

    .ready .mount {
      opacity: 1;
    }

    .loading {
      position: absolute;
      inset: 0;
      display: flex;
      align-items: center;
      justify-content: center;
      gap: 0.75rem;
      color: var(--text-muted);
      font-size: 0.95rem;
    }

    .spinner {
      width: 20px;
      height: 20px;
      border-radius: 50%;
      border: 2px solid var(--glass-border);
      border-top-color: var(--text);
      animation: spin 0.8s linear infinite;
    }

    .notice {
      margin: 1rem;
      flex-wrap: wrap;
    }

    @keyframes spin {
      to {
        transform: rotate(360deg);
      }
    }

    @media (prefers-reduced-motion: reduce) {
      .spinner {
        animation-duration: 2.4s;
      }
    }
  `,
})
export class StripeCheckout implements OnInit {
  private readonly payments = inject(PaymentApi);
  private readonly mountPoint = viewChild.required<ElementRef<HTMLElement>>('mount');

  /** Référence de la réservation à payer. */
  readonly reference = input.required<string>();
  /** Stripe a terminé le paiement (le statut reste à vérifier côté serveur). */
  readonly completed = output<void>();

  protected readonly state = signal<State>('loading');
  protected readonly error = signal<string | null>(null);

  private checkout: StripeEmbeddedCheckout | null = null;
  private destroyed = false;

  constructor() {
    inject(DestroyRef).onDestroy(() => {
      this.destroyed = true;
      this.dispose();
    });
  }

  ngOnInit(): void {
    void this.open();
  }

  protected retry(): void {
    void this.open();
  }

  private async open(): Promise<void> {
    this.dispose();
    this.state.set('loading');
    this.error.set(null);
    try {
      const session = await firstValueFrom(this.payments.checkout(this.reference()));
      // Stripe.js est chargé à la demande depuis js.stripe.com (obligatoire pour la conformité PCI).
      const { loadStripe } = await import('@stripe/stripe-js/pure');
      const stripe = await loadStripe(session.publishableKey);
      if (!stripe) throw new Error('Stripe.js indisponible');
      const checkout = await stripe.createEmbeddedCheckoutPage({
        clientSecret: session.clientSecret,
        onComplete: () => this.completed.emit(),
      });
      if (this.destroyed) {
        checkout.destroy();
        return;
      }
      this.checkout = checkout;
      checkout.mount(this.mountPoint().nativeElement);
      this.state.set('ready');
    } catch (error) {
      if (this.destroyed) return;
      this.state.set('error');
      this.error.set(
        error instanceof HttpErrorResponse
          ? paymentErrorMessage(error)
          : 'Impossible de charger Stripe. Vérifiez votre connexion ou un bloqueur de publicité.',
      );
    }
  }

  /** Une seule instance Stripe Checkout peut exister à la fois dans la page. */
  private dispose(): void {
    this.checkout?.destroy();
    this.checkout = null;
  }
}
