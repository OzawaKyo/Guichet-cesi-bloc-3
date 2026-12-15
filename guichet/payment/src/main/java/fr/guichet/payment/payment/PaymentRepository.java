package fr.guichet.payment.payment;

import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;

import jakarta.persistence.LockModeType;

public interface PaymentRepository extends JpaRepository<Payment, Long> {

    boolean existsByReservationReference(String reference);

    Optional<Payment> findByReservationReference(String reference);

    /** Verrouille le paiement : retour client et webhook Stripe peuvent arriver en même temps. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from Payment p where p.reservationReference = :reference")
    Optional<Payment> lockByReference(String reference);
}
