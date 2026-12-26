# Login GCP backend

## Run locally on Windows

The local app connects to the **live** `full-stack-gcp-app` Firebase project.
Changes made while testing can affect real users and data.

### 1. Set up this clone

Install Git, JDK 25, [VS Code](https://code.visualstudio.com/) with the
Extension Pack for Java, and the [Google Cloud CLI](https://cloud.google.com/sdk/docs/install).
Open a new PowerShell window after installation. Clone the repository and
open it in VS Code.

Run this command in the VS Code terminal:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\setup-local.ps1
```

- **New device:** sign in when prompted; setup downloads the local settings.
- **Device with existing local settings:** setup reuses them without signing in.

Setup creates `.vscode\launch.json` for this clone if it is missing. This
file is local and gitignored.

### 2. Start the app

Choose **one** of these options:

- **VS Code:** open `LoginGcpApplication.java` and click **Run** above `main`.
  Stop the app using VS Code's **Stop** button.
- **Terminal:** run the command below. Stop the app with Ctrl+C.

  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\start-local.ps1
  ```

The app listens on `http://localhost:8080`. Don't start both options at the
same time. The frontend is allowed at `http://localhost:3000` by default.

### Troubleshooting local setup

If VS Code doesn't pick up a newly created launch file, reload its window.
Setup does not overwrite an existing launch file; it must load
`${env:LOCALAPPDATA}\login-gcp-local\settings.env` for the application.

To replace existing local settings with current secret versions, run:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\setup-local.ps1 -Force
```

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
computer or key is compromised.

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
