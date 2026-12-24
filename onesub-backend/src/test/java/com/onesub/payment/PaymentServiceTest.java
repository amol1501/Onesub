package com.onesub.payment;

import com.onesub.exception.UnauthorizedException;
import com.onesub.enums.PaymentStatus;
import com.onesub.payment.dto.PaymentRequest;
import com.onesub.payment.dto.PaymentResponse;
import com.onesub.payment.entity.PaymentHistory;
import com.onesub.payment.repository.PaymentHistoryRepository;
import com.onesub.payment.service.PaymentService;
import com.onesub.subscription.entity.UserSubscription;
import com.onesub.subscription.repository.UserSubscriptionRepository;
import com.onesub.user.entity.User;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.lang.reflect.Constructor;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class PaymentServiceTest {
    @Test
    void preventsPaymentLookupThroughAnotherUsersSubscription() {
        PaymentHistoryRepository payments = mock(PaymentHistoryRepository.class);
        UserSubscriptionRepository subscriptions = mock(UserSubscriptionRepository.class);
        PaymentService service = new PaymentService(payments, subscriptions);

        User user = new User();
        user.setId(2L);
        when(subscriptions.findByIdAndUser(55L, user)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.list(55L, user,
                org.springframework.data.domain.PageRequest.of(0, 20)))
                .isInstanceOf(UnauthorizedException.class);
    }

    // Regression for alert onesub-poc-payment-endpoint-5xx (2026-12-24): GET
    // /api/v1/subscriptions/{id}/payments returned 500 because PaymentService
    // threw ONESUB_PAYMENT_DEMO_FAILURE whenever an environment flag was set.
    @Test
    void listsPaymentsForOwnedSubscription() {
        PaymentHistoryRepository payments = mock(PaymentHistoryRepository.class);
        UserSubscriptionRepository subscriptions = mock(UserSubscriptionRepository.class);
        PaymentService service = new PaymentService(payments, subscriptions);
        User user = new User();
        UserSubscription subscription = ownedSubscription();
        PageRequest page = PageRequest.of(0, 20);
        PaymentHistory record = new PaymentHistory();
        record.setId(9L);
        record.setSubscription(subscription);
        record.setCurrency("USD");
        when(subscriptions.findByIdAndUser(55L, user)).thenReturn(Optional.of(subscription));
        when(payments.findBySubscription(subscription, page))
                .thenReturn(new PageImpl<>(List.of(record), page, 1));

        Page<PaymentResponse> result = service.list(55L, user, page);

        assertThat(result.getTotalElements()).isEqualTo(1);
        assertThat(result.getContent().get(0).subscriptionId()).isEqualTo(55L);
        verify(payments).findBySubscription(subscription, page);
    }

    @Test
    void createsPaymentForOwnedSubscription() {
        PaymentHistoryRepository payments = mock(PaymentHistoryRepository.class);
        UserSubscriptionRepository subscriptions = mock(UserSubscriptionRepository.class);
        PaymentService service = new PaymentService(payments, subscriptions);
        User user = new User();
        UserSubscription subscription = ownedSubscription();
        when(subscriptions.findByIdAndUser(55L, user)).thenReturn(Optional.of(subscription));
        when(payments.save(any(PaymentHistory.class))).thenAnswer(call -> call.getArgument(0));
        PaymentRequest request = new PaymentRequest(
                BigDecimal.ONE, "USD", LocalDate.of(2026, 12, 24), PaymentStatus.PAID, null);

        PaymentResponse response = service.create(55L, user, request);

        assertThat(response.subscriptionId()).isEqualTo(55L);
        assertThat(response.amount()).isEqualByComparingTo(BigDecimal.ONE);
        verify(payments).save(any(PaymentHistory.class));
    }

    @Test
    void paymentServiceHasNoRuntimeFaultInjectionSwitch() {
        Constructor<?>[] constructors = PaymentService.class.getConstructors();

        assertThat(constructors).hasSize(1);
        assertThat(constructors[0].getParameterTypes()).containsExactly(
                PaymentHistoryRepository.class, UserSubscriptionRepository.class);
    }

    private static UserSubscription ownedSubscription() {
        UserSubscription subscription = new UserSubscription();
        subscription.setId(55L);
        subscription.setCurrency("USD");
        return subscription;
    }
}
