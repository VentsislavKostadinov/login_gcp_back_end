package com.back_end.login_gcp.user.service;

import com.back_end.login_gcp.user.dto.UserProfileResponse;
import com.google.cloud.Timestamp;
import com.google.cloud.firestore.DocumentSnapshot;
import com.google.cloud.firestore.Firestore;
import java.time.Instant;
import java.util.concurrent.ExecutionException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

@Service
public class UserProfileService {

    private static final Logger log = LoggerFactory.getLogger(UserProfileService.class);

    private final Firestore firestore;
    private final FirebaseTokenVerifier tokenVerifier;

    public UserProfileService(Firestore firestore, FirebaseTokenVerifier tokenVerifier) {
        this.firestore = firestore;
        this.tokenVerifier = tokenVerifier;
    }

    public UserProfileResponse getCurrentUser(String authorizationHeader) {
        String uid = tokenVerifier.getUserId(authorizationHeader);
        DocumentSnapshot profile;
        try {
            profile = firestore.collection("users").document(uid).get().get();
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Could not retrieve the user profile");
        } catch (ExecutionException exception) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Could not retrieve the user profile");
        }

        if (!profile.exists()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "User profile not found");
        }
        String email = profile.getString("email");
        if (email == null || email.isBlank()) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "User profile has no email");
        }
        Timestamp createdAt = profile.getTimestamp("createdAt");
        if (createdAt == null) {
            log.warn("User profile {} has no creation timestamp", uid);
            return new UserProfileResponse(uid, email, null);
        }
        String createdAtUtc = Instant.ofEpochSecond(createdAt.getSeconds(), createdAt.getNanos()).toString();
        return new UserProfileResponse(uid, email, createdAtUtc);
    }
}
