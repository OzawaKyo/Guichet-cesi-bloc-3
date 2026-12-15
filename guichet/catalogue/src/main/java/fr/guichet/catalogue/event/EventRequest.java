package fr.guichet.catalogue.event;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record EventRequest(
        @NotBlank @Size(max = 150) String title,
        @Size(max = 150) String artist,
        @Size(max = 2000) String description,
        @NotNull EventCategory category,
        @NotNull LocalDateTime startsAt,
        @NotNull Long venueId,
        @NotNull @DecimalMin("0.00") @Digits(integer = 8, fraction = 2) BigDecimal priceFrom,
        @Size(max = 500) String imageUrl) {
}
