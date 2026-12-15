package fr.guichet.reservation.booking;

import java.net.URI;
import java.util.List;

import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import fr.guichet.reservation.inventory.AvailabilityDto;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;

@RestController
@RequestMapping("/api/reservations")
public class ReservationController {

    private final ReservationService service;

    public ReservationController(ReservationService service) {
        this.service = service;
    }

    @PostMapping
    public ResponseEntity<ReservationDto> book(@Valid @RequestBody ReservationRequest request) {
        ReservationDto created = service.book(request);
        return ResponseEntity.created(URI.create("/api/reservations/" + created.reference())).body(created);
    }

    @GetMapping
    public List<ReservationDto> byEmail(@RequestParam @NotBlank @Email String email) {
        return service.byEmail(email);
    }

    @GetMapping("/{reference}")
    public ReservationDto byReference(@PathVariable String reference) {
        return service.byReference(reference);
    }

    @PostMapping("/{reference}/cancel")
    public ReservationDto cancel(@PathVariable String reference) {
        return service.cancel(reference);
    }

    @GetMapping("/availability/{eventId}")
    public AvailabilityDto availability(@PathVariable long eventId) {
        return service.availability(eventId);
    }
}
