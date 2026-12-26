# Login GCP backend

## Run locally on Windows

The local app connects to the **live** `full-stack-gcp-app` Firebase project.
Changes made while testing can affect real users and data.

On each computer:

1. Install Git, JDK 25, [VS Code](https://code.visualstudio.com/), and the
   [Google Cloud CLI](https://cloud.google.com/sdk/docs/install). Open a new
   PowerShell window after installation.
2. Clone this repository and open its folder in VS Code.
3. In the VS Code terminal, run the one-time setup:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup-local.ps1
   ```

   A browser opens for Google sign-in. Use an account that has permission to
   access the project's local-development secrets. After sign-in, setup
   downloads the settings automatically.

4. Start the backend by opening `LoginGcpApplication.java` and clicking
   **Run** (or **Debug**) above `main`. Setup creates a VS Code launch
   configuration that loads the settings. You can also start it from the VS
   Code terminal:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\start-local.ps1
   ```

The local backend listens on `http://localhost:8080`. Stop it with VS Code's
**Stop** button, or with Ctrl+C when started from the terminal.
The frontend is allowed at `http://localhost:3000` by default.

Setup downloads the Firebase service-account key, Firebase API key, Gmail
username and app password from Secret Manager. The Google account must have
`roles/secretmanager.secretAccessor` on these secrets:

- `login-gcp-local-firebase-credentials`
- `login-gcp-local-firebase-api-key`
- `login-gcp-local-mail-username`
- `login-gcp-local-mail-password`

The settings and service-account key are stored in
`%LOCALAPPDATA%\login-gcp-local` (for example,
`C:\Users\YourName\AppData\Local\login-gcp-local`), outside the repository. Treat them as
passwords: do not commit, share, or put them on an untrusted computer. Anyone
with the key can access the project's Firebase resources. Revoke the key if a
computer or key is compromised. To replace existing local settings with the
current secret versions, rerun step 3 with `-Force` at the end.

The previously exposed Gmail app password still needs to be rotated. After
rotation, update the Cloud Run email setting and the
`login-gcp-local-mail-password` secret, then rerun setup with `-Force`.

## Deployed backend

The Cloud Run backend is `https://login-gcp-sunidday2q-ew.a.run.app`.
API endpoints are under `/api/v1/users`.

`GET /api/v1/users/me` returns the signed-in user's `uid`, `email`, and
`createdAt` (an ISO 8601 UTC timestamp, or `null` if not stored). Set
`Authorization: Bearer <idToken>` using the ID token returned by login.

**Security warning:** pending registration passwords are currently stored in
plaintext in Firestore. Do not treat the registration flow as production-ready.
