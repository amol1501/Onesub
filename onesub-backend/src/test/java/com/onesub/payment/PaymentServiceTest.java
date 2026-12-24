package com.onesub.payment;

import com.onesub.exception.UnauthorizedException;
import com.onesub.payment.dto.PaymentRequest;
import com.onesub.payment.repository.PaymentHistoryRepository;
import com.onesub.payment.service.PaymentService;
import com.onesub.subscription.entity.UserSubscription;
import com.onesub.subscription.repository.UserSubscriptionRepository;
import com.onesub.user.entity.User;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class PaymentServiceTest {
    @Test
    void preventsPaymentLookupThroughAnotherUsersSubscription() {
        PaymentHistoryRepository payments = mock(PaymentHistoryRepository.class);
        UserSubscriptionRepository subscriptions = mock(UserSubscriptionRepository.class);
        PaymentService service = new PaymentService(payments, subscriptions, true);

        User user = new User();
        user.setId(2L);
        when(subscriptions.findByIdAndUser(55L, user)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.list(55L, user,
                org.springframework.data.domain.PageRequest.of(0, 20)))
                .isInstanceOf(UnauthorizedException.class);
    }

    @Test
    void demoFailureStopsOwnedPaymentReadsWithoutQueryingPaymentRecords() {
        PaymentHistoryRepository payments = mock(PaymentHistoryRepository.class);
        UserSubscriptionRepository subscriptions = mock(UserSubscriptionRepository.class);
        PaymentService service = new PaymentService(payments, subscriptions, true);
        User user = new User();
        UserSubscription subscription = new UserSubscription();
        when(subscriptions.findByIdAndUser(55L, user)).thenReturn(Optional.of(subscription));

        assertThatThrownBy(() -> service.list(55L, user, PageRequest.of(0, 20)))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("ONESUB_PAYMENT_DEMO_FAILURE");
        verifyNoInteractions(payments);
    }

    @Test
    void demoFailureStopsPaymentCreationWithoutWriting() {
        PaymentHistoryRepository payments = mock(PaymentHistoryRepository.class);
        UserSubscriptionRepository subscriptions = mock(UserSubscriptionRepository.class);
        PaymentService service = new PaymentService(payments, subscriptions, true);
        User user = new User();
        UserSubscription subscription = new UserSubscription();
        when(subscriptions.findByIdAndUser(55L, user)).thenReturn(Optional.of(subscription));
        PaymentRequest request = new PaymentRequest(
                BigDecimal.ONE, "USD", LocalDate.now(), com.onesub.enums.PaymentStatus.PAID, null);

        assertThatThrownBy(() -> service.create(55L, user, request))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("ONESUB_PAYMENT_DEMO_FAILURE");
        verifyNoInteractions(payments);
    }

    @Test
    void paymentsWorkNormallyWhenDemoFailureIsDisabled() {
        PaymentHistoryRepository payments = mock(PaymentHistoryRepository.class);
        UserSubscriptionRepository subscriptions = mock(UserSubscriptionRepository.class);
        PaymentService service = new PaymentService(payments, subscriptions, false);
        User user = new User();
        UserSubscription subscription = new UserSubscription();
        PageRequest page = PageRequest.of(0, 20);
        when(subscriptions.findByIdAndUser(55L, user)).thenReturn(Optional.of(subscription));
        when(payments.findBySubscription(subscription, page)).thenReturn(Page.empty(page));

        assertThat(service.list(55L, user, page).getTotalElements()).isZero();
    }
}
