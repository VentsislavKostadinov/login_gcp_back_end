package com.back_end.login_gcp.user.controller;

import com.back_end.login_gcp.user.dto.UserProfileResponse;
import com.back_end.login_gcp.user.service.UserDeletionService;
import com.back_end.login_gcp.user.service.UserProfileService;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/users")
public class UserController {

    private final UserDeletionService userDeletionService;
    private final UserProfileService userProfileService;

    public UserController(UserDeletionService userDeletionService, UserProfileService userProfileService) {
        this.userDeletionService = userDeletionService;
        this.userProfileService = userProfileService;
    }

    @GetMapping("/me")
    public UserProfileResponse getCurrentUser(@RequestHeader(value = "Authorization", required = false) String authorizationHeader) {
        return userProfileService.getCurrentUser(authorizationHeader);
    }

    @DeleteMapping("/me")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteCurrentUser(@RequestHeader("Authorization") String authorizationHeader) {
        userDeletionService.deleteCurrentUser(authorizationHeader);
    }
}
