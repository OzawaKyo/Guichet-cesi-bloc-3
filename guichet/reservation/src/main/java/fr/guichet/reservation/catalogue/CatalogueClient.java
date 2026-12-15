package fr.guichet.reservation.catalogue;

import java.time.Duration;
import java.util.Optional;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

import fr.guichet.reservation.common.CatalogueUnavailableException;

/** Client HTTP du service catalogue. */
@Component
public class CatalogueClient {

    private final RestClient restClient;

    public CatalogueClient(RestClient.Builder builder,
            @Value("${reservation.catalogue.base-url}") String baseUrl,
            @Value("${reservation.catalogue.timeout}") Duration timeout) {
        SimpleClientHttpRequestFactory requestFactory = new SimpleClientHttpRequestFactory();
        requestFactory.setConnectTimeout(timeout);
        requestFactory.setReadTimeout(timeout);
        this.restClient = builder.baseUrl(baseUrl).requestFactory(requestFactory).build();
    }

    /** L'événement, vide s'il n'existe pas ; CatalogueUnavailableException si le catalogue est injoignable. */
    public Optional<CatalogueEvent> findEvent(long eventId) {
        try {
            return Optional.ofNullable(restClient.get()
                    .uri("/api/events/{id}", eventId)
                    .retrieve()
                    .body(CatalogueEvent.class));
        } catch (HttpClientErrorException ex) {
            if (ex.getStatusCode().isSameCodeAs(HttpStatus.NOT_FOUND)) {
                return Optional.empty();
            }
            throw new CatalogueUnavailableException(ex);
        } catch (RestClientException ex) {
            throw new CatalogueUnavailableException(ex);
        }
    }
}
