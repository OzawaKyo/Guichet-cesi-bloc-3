package fr.guichet.reservation.booking;

import java.security.SecureRandom;

import org.springframework.stereotype.Component;

/** Références lisibles du type « G-7KQ2M9XH » (sans 0/O ni 1/I pour éviter les confusions). */
@Component
public class ReferenceGenerator {

    private static final char[] ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".toCharArray();
    private static final int LENGTH = 8;

    private final SecureRandom random = new SecureRandom();

    public String next() {
        StringBuilder sb = new StringBuilder("G-");
        for (int i = 0; i < LENGTH; i++) {
            sb.append(ALPHABET[random.nextInt(ALPHABET.length)]);
        }
        return sb.toString();
    }
}
