package com.back_end.login_gcp.user;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.mockStatic;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.back_end.login_gcp.user.controller.UserController;
import com.back_end.login_gcp.user.service.FirebaseTokenVerifier;
import com.back_end.login_gcp.user.service.UserDeletionService;
import com.back_end.login_gcp.user.service.UserProfileService;
import com.google.api.core.ApiFuture;
import com.google.cloud.Timestamp;
import com.google.cloud.firestore.CollectionReference;
import com.google.cloud.firestore.DocumentReference;
import com.google.cloud.firestore.DocumentSnapshot;
import com.google.cloud.firestore.Firestore;
import com.google.cloud.firestore.WriteResult;
import com.google.firebase.FirebaseApp;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import com.google.firebase.auth.FirebaseToken;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.MockedStatic;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

@ExtendWith(MockitoExtension.class)
class UserProfileEndpointTest {

    @Mock private FirebaseApp firebaseApp;
    @Mock private FirebaseAuth firebaseAuth;
    @Mock private FirebaseToken token;
    @Mock private Firestore firestore;
    @Mock private CollectionReference users;
    @Mock private DocumentReference document;
    @Mock private ApiFuture<DocumentSnapshot> profileFuture;
    @Mock private ApiFuture<WriteResult> deleteFuture;
    @Mock private DocumentSnapshot profile;

    private MockMvc mvc;

    @BeforeEach
    void setUp() {
        FirebaseTokenVerifier verifier = new FirebaseTokenVerifier(firebaseApp);
        mvc = MockMvcBuilders.standaloneSetup(new UserController(
                new UserDeletionService(firebaseApp, firestore, verifier),
                new UserProfileService(firestore, verifier))).build();
    }

    @Test
    void returnsOnlyTheAuthenticatedUsersProfile() throws Exception {
        try (MockedStatic<FirebaseAuth> auth = mockStatic(FirebaseAuth.class)) {
            authenticated(auth);
            when(firestore.collection("users")).thenReturn(users);
            when(users.document("user-123")).thenReturn(document);
            when(document.get()).thenReturn(profileFuture);
            when(profileFuture.get()).thenReturn(profile);
            when(profile.exists()).thenReturn(true);
            when(profile.getString("email")).thenReturn("person@example.com");
            when(profile.getTimestamp("createdAt"))
                    .thenReturn(Timestamp.ofTimeSecondsAndNanos(0, 123456789), null);

            mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer valid-token"))
                    .andExpect(status().isOk())
                    .andExpect(content().string("{\"uid\":\"user-123\",\"email\":\"person@example.com\","
                            + "\"createdAt\":\"1970-01-01T00:00:00.123456789Z\"}"));

            mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer valid-token"))
                    .andExpect(status().isOk())
                    .andExpect(content().string("{\"uid\":\"user-123\",\"email\":\"person@example.com\","
                            + "\"createdAt\":null}"));
        }
    }

    @Test
    void rejectsMissingOrInvalidAuthorization() throws Exception {
        mvc.perform(get("/api/v1/users/me"))
                .andExpect(status().isUnauthorized());
        mvc.perform(get("/api/v1/users/me").header("Authorization", "Basic invalid"))
                .andExpect(status().isUnauthorized());
        mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer "))
                .andExpect(status().isUnauthorized());

        try (MockedStatic<FirebaseAuth> auth = mockStatic(FirebaseAuth.class)) {
            auth.when(() -> FirebaseAuth.getInstance(firebaseApp)).thenReturn(firebaseAuth);
            when(firebaseAuth.verifyIdToken("bad-token")).thenThrow(mock(FirebaseAuthException.class));
            mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer bad-token"))
                    .andExpect(status().isUnauthorized());
        }
        verifyNoInteractions(firestore);
    }

    @Test
    void reportsMissingProfile() throws Exception {
        try (MockedStatic<FirebaseAuth> auth = mockStatic(FirebaseAuth.class)) {
            authenticated(auth);
            when(firestore.collection("users")).thenReturn(users);
            when(users.document("user-123")).thenReturn(document);
            when(document.get()).thenReturn(profileFuture);
            when(profileFuture.get()).thenReturn(profile);
            when(profile.exists()).thenReturn(false);

            mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer valid-token"))
                    .andExpect(status().isNotFound());
        }
    }

    @Test
    void deletionStillUsesTheVerifiedUserId() throws Exception {
        try (MockedStatic<FirebaseAuth> auth = mockStatic(FirebaseAuth.class)) {
            authenticated(auth);
            when(firestore.collection("users")).thenReturn(users);
            when(users.document("user-123")).thenReturn(document);
            when(document.delete()).thenReturn(deleteFuture);

            mvc.perform(delete("/api/v1/users/me").header("Authorization", "Bearer valid-token"))
                    .andExpect(status().isNoContent());
            verify(firebaseAuth).deleteUser("user-123");
        }
    }

    private void authenticated(MockedStatic<FirebaseAuth> auth) throws FirebaseAuthException {
        auth.when(() -> FirebaseAuth.getInstance(firebaseApp)).thenReturn(firebaseAuth);
        when(firebaseAuth.verifyIdToken("valid-token")).thenReturn(token);
        when(token.getUid()).thenReturn("user-123");
    }
}
