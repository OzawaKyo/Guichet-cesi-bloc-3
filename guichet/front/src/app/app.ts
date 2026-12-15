import { Component } from '@angular/core';
import { RouterOutlet } from '@angular/router';

import { SiteHeader } from './shared/site-header/site-header';

@Component({
  imports: [RouterOutlet, SiteHeader],
  selector: 'g-root',
  styleUrl: './app.scss',
  templateUrl: './app.html',
})
export class App {}
