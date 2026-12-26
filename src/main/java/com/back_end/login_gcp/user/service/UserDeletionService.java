package com.back_end.login_gcp.user.service;

import com.google.cloud.firestore.Firestore;
import com.google.firebase.FirebaseApp;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import java.util.concurrent.ExecutionException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

@Service
public class UserDeletionService {

    private final FirebaseApp firebaseApp;
    private final Firestore firestore;
    private final FirebaseTokenVerifier tokenVerifier;

    public UserDeletionService(FirebaseApp firebaseApp, Firestore firestore, FirebaseTokenVerifier tokenVerifier) {
        this.firebaseApp = firebaseApp;
        this.firestore = firestore;
        this.tokenVerifier = tokenVerifier;
    }

    public void deleteCurrentUser(String authorizationHeader) {
        // The uid always comes from the verified token, never from client input, so a user can only delete their own account.
        String uid = tokenVerifier.getUserId(authorizationHeader);

        try {
            firestore.collection("users").document(uid).delete().get();
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Could not delete the user profile");
        } catch (ExecutionException exception) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Could not delete the user profile");
        }

        try {
            FirebaseAuth.getInstance(firebaseApp).deleteUser(uid);
        } catch (FirebaseAuthException exception) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Could not delete the user account");
        }
    }
}
