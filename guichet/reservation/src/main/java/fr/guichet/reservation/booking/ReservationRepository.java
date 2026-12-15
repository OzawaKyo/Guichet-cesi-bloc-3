package fr.guichet.reservation.booking;

import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;

public interface ReservationRepository extends JpaRepository<Reservation, Long> {

    Optional<Reservation> findByReference(String reference);

    List<Reservation> findByCustomerEmailIgnoreCaseOrderByCreatedAtDesc(String email);
}
