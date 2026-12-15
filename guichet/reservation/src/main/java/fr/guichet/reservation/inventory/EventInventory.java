package fr.guichet.reservation.inventory;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** Places d'un événement : capacité totale et places déjà réservées. */
@Entity
@Table(name = "event_inventory")
public class EventInventory {

    @Id
    @Column(name = "event_id")
    private Long eventId;

    @Column(nullable = false)
    private int capacity;

    @Column(nullable = false)
    private int reserved;

    protected EventInventory() {
    }

    public EventInventory(Long eventId, int capacity) {
        this.eventId = eventId;
        this.capacity = capacity;
    }

    public int remaining() {
        return capacity - reserved;
    }

    public void reserve(int quantity) {
        reserved += quantity;
    }

    public void release(int quantity) {
        reserved = Math.max(0, reserved - quantity);
    }

    public Long getEventId() {
        return eventId;
    }

    public int getCapacity() {
        return capacity;
    }

    public int getReserved() {
        return reserved;
    }
}
