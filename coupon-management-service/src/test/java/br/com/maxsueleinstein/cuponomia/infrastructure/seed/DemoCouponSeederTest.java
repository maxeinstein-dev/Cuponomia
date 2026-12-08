package br.com.maxsueleinstein.cuponomia.infrastructure.seed;

import br.com.maxsueleinstein.cuponomia.application.dto.CreateCouponRequest;
import br.com.maxsueleinstein.cuponomia.application.usecase.CreateCouponUseCase;
import br.com.maxsueleinstein.cuponomia.application.usecase.DeactivateCouponUseCase;
import br.com.maxsueleinstein.cuponomia.domain.repository.CouponRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.math.BigDecimal;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
@DisplayName("DemoCouponSeeder")
class DemoCouponSeederTest {

    @Mock
    private CouponRepository couponRepository;
    @Mock
    private CreateCouponUseCase createCouponUseCase;
    @Mock
    private DeactivateCouponUseCase deactivateCouponUseCase;

    private DemoCouponSeeder seeder;

    @BeforeEach
    void setUp() {
        seeder = new DemoCouponSeeder(couponRepository, createCouponUseCase, deactivateCouponUseCase);
    }

    @Test
    @DisplayName("cria os cupons de demonstracao pelos casos de uso, que publicam os eventos")
    void shouldCreateDemoCouponsThroughUseCases() {
        when(couponRepository.existsByCode(anyString())).thenReturn(false);

        seeder.run(null);

        ArgumentCaptor<CreateCouponRequest> requests = ArgumentCaptor.forClass(CreateCouponRequest.class);
        verify(createCouponUseCase, times(4)).execute(requests.capture());
        List<String> codes = requests.getAllValues().stream().map(CreateCouponRequest::code).toList();
        assertThat(codes).containsExactlyInAnyOrder("MAX50", "BEMVINDO25", "EXPIRADO20", "INATIVO30");

        CreateCouponRequest max50 = requests.getAllValues().stream()
                .filter(request -> request.code().equals("MAX50")).findFirst().orElseThrow();
        assertThat(max50.discountType()).isEqualTo("PERCENTAGE");
        assertThat(max50.discountValue()).isEqualByComparingTo(new BigDecimal("50"));
        assertThat(max50.rules().minimumOrderValue()).isEqualByComparingTo(new BigDecimal("16000.00"));

        verify(deactivateCouponUseCase).execute("INATIVO30");
    }

    @Test
    @DisplayName("nao recria nem desativa de novo cupom que ja existe")
    void shouldSkipCouponsThatAlreadyExist() {
        when(couponRepository.existsByCode(anyString())).thenReturn(true);

        seeder.run(null);

        verify(createCouponUseCase, never()).execute(any());
        verify(deactivateCouponUseCase, never()).execute(anyString());
    }
}
