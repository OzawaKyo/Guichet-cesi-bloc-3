package fr.guichet.payment.payment;

import java.util.Map;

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

    /** Ouvre la page de paiement Stripe : le front redirige le client vers « url ». */
    @PostMapping("/{reference}/checkout")
    public Map<String, String> checkout(@PathVariable String reference) {
        return Map.of("url", service.startCheckout(reference));
    }

    /** Appelé par le front au retour de Stripe. */
    @PostMapping("/{reference}/confirm")
    public PaymentDto confirm(@PathVariable String reference) {
        return service.confirm(reference);
    }

    @GetMapping("/{reference}")
    public PaymentDto get(@PathVariable String reference) {
        return service.get(reference);
    }
}
