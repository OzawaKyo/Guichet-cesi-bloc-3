package fr.guichet.payment.payment;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/payments")
public class PaymentController {

    private final PaymentService service;

    public PaymentController(PaymentService service) {
        this.service = service;
    }

    /** Prépare le formulaire Stripe affiché dans le site (Embedded Checkout). */
    @PostMapping("/{reference}/checkout")
    public EmbeddedCheckout checkout(@PathVariable String reference) {
        return service.startCheckout(reference);
    }

    /** Appelé par le front quand Stripe signale la fin du paiement. */
    @PostMapping("/{reference}/confirm")
    public PaymentDto confirm(@PathVariable String reference) {
        return service.confirm(reference);
    }

    @GetMapping("/{reference}")
    public PaymentDto get(@PathVariable String reference) {
        return service.get(reference);
    }
}
