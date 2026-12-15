package fr.guichet.reservation.inventory;

import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

import jakarta.persistence.LockModeType;

public interface EventInventoryRepository extends JpaRepository<EventInventory, Long> {

    /** Crée la ligne de stock si elle n'existe pas (sans erreur si deux réservations arrivent en même temps). */
    @Modifying
    @Query(value = "INSERT INTO event_inventory (event_id, capacity, reserved) VALUES (:eventId, :capacity, 0) "
            + "ON CONFLICT (event_id) DO NOTHING", nativeQuery = true)
    void createIfAbsent(long eventId, int capacity);

    /** Verrouille la ligne (SELECT … FOR UPDATE) : deux réservations simultanées ne peuvent pas survendre. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select i from EventInventory i where i.eventId = :eventId")
    Optional<EventInventory> findForUpdate(long eventId);
}
