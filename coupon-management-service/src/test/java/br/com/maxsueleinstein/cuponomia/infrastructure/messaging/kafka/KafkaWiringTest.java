package br.com.maxsueleinstein.cuponomia.infrastructure.messaging.kafka;

import br.com.maxsueleinstein.cuponomia.application.port.CouponEventPublisher;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.test.context.ActiveProfiles;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Sobe o contexto fora do perfil "test", como no Docker, com o Kafka ligado.
 * O produtor do Kafka so conecta no primeiro envio, entao o teste nao precisa de broker.
 */
@SpringBootTest(
        webEnvironment = SpringBootTest.WebEnvironment.NONE,
        properties = {
                "spring.datasource.url=jdbc:h2:mem:coupon_management_kafka_wiring;DB_CLOSE_DELAY=-1",
                "spring.jpa.show-sql=false",
                "spring.kafka.bootstrap-servers=localhost:1",
                "cuponomia.kafka.enabled=true"
        })
@ActiveProfiles("dev")
class KafkaWiringTest {

    @Autowired
    private CouponEventPublisher couponEventPublisher;

    @Autowired
    private KafkaTemplate<?, ?> kafkaTemplate;

    @Test
    void shouldPublishCouponEventsThroughKafkaWhenKafkaIsEnabled() {
        assertThat(couponEventPublisher).isInstanceOf(KafkaCouponEventPublisher.class);
        assertThat(kafkaTemplate).isNotNull();
    }
}
