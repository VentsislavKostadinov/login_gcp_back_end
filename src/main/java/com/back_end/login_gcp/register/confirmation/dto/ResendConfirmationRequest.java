package com.back_end.login_gcp.register.confirmation.dto;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;

public record ResendConfirmationRequest(@NotBlank @Email String email) {
}
