package fr.guichet.reservation.inventory;

public record AvailabilityDto(Long eventId, int capacity, int reserved, int remaining) {

    public static AvailabilityDto from(EventInventory inventory) {
        return new AvailabilityDto(inventory.getEventId(), inventory.getCapacity(), inventory.getReserved(),
                inventory.remaining());
    }
}
