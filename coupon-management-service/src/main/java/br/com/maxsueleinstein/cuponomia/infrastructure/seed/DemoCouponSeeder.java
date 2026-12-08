package br.com.maxsueleinstein.cuponomia.infrastructure.seed;

import br.com.maxsueleinstein.cuponomia.application.dto.CreateCouponRequest;
import br.com.maxsueleinstein.cuponomia.application.dto.CreateCouponRequest.RulesRequest;
import br.com.maxsueleinstein.cuponomia.application.usecase.CreateCouponUseCase;
import br.com.maxsueleinstein.cuponomia.application.usecase.DeactivateCouponUseCase;
import br.com.maxsueleinstein.cuponomia.domain.repository.CouponRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;

/**
 * Cria os cupons de demonstracao na subida, quando ainda nao existem.
 *
 * <p>Diferente do data.sql do perfil dev, passa pelos casos de uso: cada cupom criado
 * (e o INATIVO30 desativado) publica o evento no Kafka, e o coupon-validation-service
 * recebe os mesmos cupons na sua projecao. Cupom que ja existe nao e tocado, entao
 * alteracoes feitas pela API sobrevivem a reinicios.
 */
@Component
@ConditionalOnProperty(name = "cuponomia.seed.demo-coupons", havingValue = "true")
public class DemoCouponSeeder implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(DemoCouponSeeder.class);

    private record DemoCoupon(CreateCouponRequest request, boolean active) {
    }

    private static final List<DemoCoupon> DEMO_COUPONS = List.of(
            new DemoCoupon(new CreateCouponRequest(
                    "MAX50",
                    "🚀 Use o cupom MAX50 e tenha 50% de desconto na sua contratação.",
                    "PERCENTAGE",
                    new BigDecimal("50.00"),
                    new RulesRequest(new BigDecimal("16000.00"), LocalDateTime.of(2027, 12, 31, 23, 59, 59), true, 10)),
                    true),
            new DemoCoupon(new CreateCouponRequest(
                    "BEMVINDO25",
                    "Cupom de boas-vindas: R$ 25 de desconto",
                    "FIXED",
                    new BigDecimal("25.00"),
                    new RulesRequest(new BigDecimal("50.00"), LocalDateTime.of(2027, 12, 31, 23, 59, 59), true, null)),
                    true),
            new DemoCoupon(new CreateCouponRequest(
                    "EXPIRADO20",
                    "Cupom expirado para teste",
                    "FIXED",
                    new BigDecimal("20.00"),
                    new RulesRequest(null, LocalDateTime.of(2025, 12, 31, 23, 59, 59), false, null)),
                    true),
            new DemoCoupon(new CreateCouponRequest(
                    "INATIVO30",
                    "Cupom desativado para teste",
                    "PERCENTAGE",
                    new BigDecimal("30.00"),
                    new RulesRequest(null, LocalDateTime.of(2027, 12, 31, 23, 59, 59), false, null)),
                    false));

    private final CouponRepository couponRepository;
    private final CreateCouponUseCase createCouponUseCase;
    private final DeactivateCouponUseCase deactivateCouponUseCase;

    public DemoCouponSeeder(CouponRepository couponRepository, CreateCouponUseCase createCouponUseCase,
            DeactivateCouponUseCase deactivateCouponUseCase) {
        this.couponRepository = couponRepository;
        this.createCouponUseCase = createCouponUseCase;
        this.deactivateCouponUseCase = deactivateCouponUseCase;
    }

    @Override
    public void run(ApplicationArguments args) {
        for (DemoCoupon demoCoupon : DEMO_COUPONS) {
            String code = demoCoupon.request().code();
            if (couponRepository.existsByCode(code)) {
                continue;
            }

            createCouponUseCase.execute(demoCoupon.request());
            if (!demoCoupon.active()) {
                deactivateCouponUseCase.execute(code);
            }
            log.info("Cupom de demonstracao {} criado", code);
        }
    }
}
