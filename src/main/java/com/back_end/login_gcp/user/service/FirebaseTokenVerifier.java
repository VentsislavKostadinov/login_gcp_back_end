package com.back_end.login_gcp.user.service;

import com.google.firebase.FirebaseApp;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

@Service
public class FirebaseTokenVerifier {

    private static final String BEARER_PREFIX = "Bearer ";

    private final FirebaseApp firebaseApp;

    public FirebaseTokenVerifier(FirebaseApp firebaseApp) {
        this.firebaseApp = firebaseApp;
    }

    public String getUserId(String authorizationHeader) {
        if (authorizationHeader == null || !authorizationHeader.startsWith(BEARER_PREFIX)
                || authorizationHeader.substring(BEARER_PREFIX.length()).isBlank()) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Missing or invalid Authorization header");
        }

        try {
            return FirebaseAuth.getInstance(firebaseApp)
                    .verifyIdToken(authorizationHeader.substring(BEARER_PREFIX.length()))
                    .getUid();
        } catch (FirebaseAuthException exception) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Invalid or expired session");
        }
    }
}
