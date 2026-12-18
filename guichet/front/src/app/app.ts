import { Component } from '@angular/core';
import { RouterLink, RouterOutlet } from '@angular/router';

import { SiteHeader } from './shared/site-header/site-header';

@Component({
  imports: [RouterOutlet, RouterLink, SiteHeader],
  selector: 'g-root',
  styleUrl: './app.scss',
  templateUrl: './app.html',
})
export class App {
  protected readonly stack = ['Angular', 'Spring Boot', 'PostgreSQL', 'Kafka', 'Stripe', 'Kubernetes'];
}
