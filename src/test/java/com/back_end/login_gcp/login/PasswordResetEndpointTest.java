package com.back_end.login_gcp.login;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.mockStatic;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.back_end.login_gcp.login.controller.LoginController;
import com.back_end.login_gcp.login.service.PasswordResetService;
import com.back_end.login_gcp.login.service.UserLoginService;
import com.google.firebase.FirebaseApp;
import com.google.firebase.auth.AuthErrorCode;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.MockedStatic;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.MediaType;
import org.springframework.mail.MailSendException;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

@ExtendWith(MockitoExtension.class)
class PasswordResetEndpointTest {

    @Mock private FirebaseApp firebaseApp;
    @Mock private FirebaseAuth firebaseAuth;
    @Mock private JavaMailSender mailSender;
    @Mock private UserLoginService userLoginService;

    private MockMvc mvc;

    @BeforeEach
    void setUp() {
        PasswordResetService resetService = new PasswordResetService(firebaseApp, mailSender, "noreply@example.com");
        mvc = MockMvcBuilders.standaloneSetup(new LoginController(userLoginService, resetService)).build();
    }

    @Test
    void emailsFirebaseResetLink() throws Exception {
        try (MockedStatic<FirebaseAuth> auth = mockStatic(FirebaseAuth.class)) {
            auth.when(() -> FirebaseAuth.getInstance(firebaseApp)).thenReturn(firebaseAuth);
            when(firebaseAuth.generatePasswordResetLink("person@example.com"))
                    .thenReturn("https://example.com/reset-link");

            request("{\"email\":\"person@example.com\"}");

            ArgumentCaptor<SimpleMailMessage> message = ArgumentCaptor.forClass(SimpleMailMessage.class);
            verify(mailSender).send(message.capture());
            assertArrayEquals(new String[] { "person@example.com" }, message.getValue().getTo());
            assertTrue(message.getValue().getText().contains("https://example.com/reset-link"));
        }
    }

    @Test
    void doesNotRevealMissingAccount() throws Exception {
        FirebaseAuthException error = mock(FirebaseAuthException.class);
        when(error.getAuthErrorCode()).thenReturn(AuthErrorCode.USER_NOT_FOUND);
        try (MockedStatic<FirebaseAuth> auth = mockStatic(FirebaseAuth.class)) {
            auth.when(() -> FirebaseAuth.getInstance(firebaseApp)).thenReturn(firebaseAuth);
            when(firebaseAuth.generatePasswordResetLink("missing@example.com")).thenThrow(error);
            request("{\"email\":\"missing@example.com\"}");
        }
        verifyNoInteractions(mailSender);
    }

    @Test
    void rejectsInvalidEmailWithoutContactingFirebase() throws Exception {
        mvc.perform(post("/api/v1/users/login/forgot-password").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"not-an-email\"}"))
                .andExpect(status().isBadRequest());
        mvc.perform(post("/api/v1/users/login/forgot-password").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"\"}"))
                .andExpect(status().isBadRequest());
        verifyNoInteractions(firebaseApp, mailSender);
    }

    @Test
    void reportsProviderAndMailFailures() throws Exception {
        FirebaseAuthException error = mock(FirebaseAuthException.class);
        try (MockedStatic<FirebaseAuth> auth = mockStatic(FirebaseAuth.class)) {
            auth.when(() -> FirebaseAuth.getInstance(firebaseApp)).thenReturn(firebaseAuth);
            when(firebaseAuth.generatePasswordResetLink("person@example.com"))
                    .thenThrow(error).thenReturn("https://example.com/reset-link");

            mvc.perform(post("/api/v1/users/login/forgot-password").contentType(MediaType.APPLICATION_JSON)
                    .content("{\"email\":\"person@example.com\"}"))
                    .andExpect(status().isBadGateway());

            doThrow(new MailSendException("SMTP unavailable")).when(mailSender).send(any(SimpleMailMessage.class));
            mvc.perform(post("/api/v1/users/login/forgot-password").contentType(MediaType.APPLICATION_JSON)
                    .content("{\"email\":\"person@example.com\"}"))
                    .andExpect(status().isBadGateway());
        }
    }

    private void request(String body) throws Exception {
        mvc.perform(post("/api/v1/users/login/forgot-password").contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isNoContent())
                .andExpect(content().string(""));
    }
}
