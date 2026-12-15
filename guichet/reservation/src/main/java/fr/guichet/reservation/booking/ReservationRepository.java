package fr.guichet.reservation.booking;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.jpa.repository.QueryHints;

import jakarta.persistence.LockModeType;
import jakarta.persistence.QueryHint;

public interface ReservationRepository extends JpaRepository<Reservation, Long> {

    Optional<Reservation> findByReference(String reference);

    List<Reservation> findByCustomerEmailIgnoreCaseOrderByCreatedAtDesc(String email);

    /** Verrouille la réservation : événements Kafka, annulation et expiration peuvent se croiser. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select r from Reservation r where r.reference = :reference")
    Optional<Reservation> lockByReference(String reference);

    /**
     * Réservations non payées dans le délai. SKIP LOCKED (timeout -2) : avec plusieurs
     * pods, chacun traite des lignes différentes.
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @QueryHints(@QueryHint(name = "jakarta.persistence.lock.timeout", value = "-2"))
    @Query("select r from Reservation r where r.status = fr.guichet.reservation.booking.ReservationStatus.PENDING_PAYMENT "
            + "and r.paymentDeadline < :now order by r.paymentDeadline")
    List<Reservation> lockOverdue(LocalDateTime now, Limit limit);
}
