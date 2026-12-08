package br.com.maxsueleinstein.cuponomia.infrastructure.messaging.kafka;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.kafka.config.KafkaListenerEndpointRegistry;
import org.springframework.kafka.listener.MessageListenerContainer;
import org.springframework.test.context.ActiveProfiles;

import java.util.Arrays;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Sobe o contexto fora do perfil "test", como no Docker, e confere que o
 * CouponProjectionListener virou um consumidor do topico de eventos de cupom.
 * O consumidor nao e iniciado, entao o teste nao precisa de broker.
 */
@SpringBootTest(
        webEnvironment = SpringBootTest.WebEnvironment.NONE,
        properties = {
                "spring.datasource.url=jdbc:h2:mem:coupon_validation_kafka_wiring;DB_CLOSE_DELAY=-1",
                "spring.jpa.show-sql=false",
                "spring.kafka.bootstrap-servers=localhost:1",
                "spring.kafka.listener.auto-startup=false"
        })
@ActiveProfiles("dev")
class KafkaWiringTest {

    @Autowired
    private ObjectProvider<KafkaListenerEndpointRegistry> registry;

    @Test
    void shouldRegisterCouponProjectionListenerOnCouponEventsTopic() {
        KafkaListenerEndpointRegistry endpointRegistry = registry.getIfAvailable();

        assertThat(endpointRegistry)
                .as("@KafkaListener so e processado com a autoconfiguracao do Kafka do Spring Boot")
                .isNotNull();
        assertThat(endpointRegistry.getListenerContainers())
                .extracting(MessageListenerContainer::getContainerProperties)
                .anySatisfy(properties -> assertThat(Arrays.asList(properties.getTopics()))
                        .containsExactly("coupon.events"));
    }
}
