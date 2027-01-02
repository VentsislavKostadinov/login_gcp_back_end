package com.back_end.login_gcp.login.service;

import com.google.firebase.FirebaseApp;
import com.google.firebase.auth.AuthErrorCode;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.mail.MailException;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

@Service
public class PasswordResetService {

    private static final Logger log = LoggerFactory.getLogger(PasswordResetService.class);

    private final FirebaseApp firebaseApp;
    private final JavaMailSender mailSender;
    private final String fromAddress;

    public PasswordResetService(FirebaseApp firebaseApp, JavaMailSender mailSender,
            @Value("${mail.from}") String fromAddress) {
        this.firebaseApp = firebaseApp;
        this.mailSender = mailSender;
        this.fromAddress = fromAddress;
    }

    public void sendResetEmail(String email) {
        String link;
        try {
            link = FirebaseAuth.getInstance(firebaseApp).generatePasswordResetLink(email);
        } catch (FirebaseAuthException exception) {
            if (exception.getAuthErrorCode() == AuthErrorCode.USER_NOT_FOUND) {
                return;
            }
            log.warn("Firebase could not generate a password reset link: authErrorCode={}, errorCode={}",
                    exception.getAuthErrorCode(), exception.getErrorCode());
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "Could not request a password reset");
        }

        SimpleMailMessage message = new SimpleMailMessage();
        message.setFrom(fromAddress);
        message.setTo(email);
        message.setSubject("Reset your password");
        message.setText("To reset your password, open this link:\n\n" + link
                + "\n\nIf you did not request a password reset, you can ignore this email.");
        try {
            mailSender.send(message);
        } catch (MailException exception) {
            log.warn("Could not send password reset email: {}", exception.getClass().getSimpleName());
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "Could not request a password reset");
        }
    }
}
