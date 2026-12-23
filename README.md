# GoldenGate Monitoring App

A Flutter app that monitors Oracle GoldenGate (Microservices Architecture) through its REST API. It is the sample app
for the Oracle blog post
[Using GoldenGate REST API Calls for Mobile Applications](https://blogs.oracle.com/dataintegration/using-goldengate-rest-api-calls-for-mobile-application).

For each connection it shows the Extracts, distribution paths and Replicats with status, lag in seconds and operations
per minute. Open tiles are refreshed every 90 seconds.

> Sample code, not an Oracle product. The GoldenGate role *User* is enough: the app changes no configuration (each lag query adds an entry to the process report file).

## Setup

Requires Flutter 3.29 or later.

```bash
flutter pub get
flutter run
```

Add a connection in the menu:

| Field | Value |
|---|---|
| Host | Name or IP, without `https://` |
| Deployment | Only with a reverse proxy, otherwise empty |
| Port | Reverse proxy port, or the port of the Administration Service |
| Use HTTPS | Without it, the password is sent unencrypted |
| Check certificate | Needed for self-signed certificates, see below |

Without a deployment, the Distribution Service is expected on the port after the Administration Service (9001 and 9002).

### Self-signed certificates

The app refuses certificates the system does not trust, before the login is sent. For a self-signed certificate, tap
**Check certificate** and compare the SHA-256 fingerprint with the one on the server:

```bash
openssl x509 -in server.crt -noout -fingerprint -sha256
```

The app then accepts exactly this certificate for this server. After a certificate change, confirm the new one.

## How it works

```mermaid
flowchart LR
  UI[widgets/] --> S[ogg_service.dart]
  UI --> B[(Hive, AES-encrypted)]
  K[Key in Keychain / Keystore] --> B
  S --> T[certificate_trust.dart]
  T -->|HTTPS, Basic Auth| A[Administration Service]
  T -->|HTTPS, Basic Auth| D[Distribution Service]
```

| Value | Extract, Replicat | Distribution path |
|---|---|---|
| List | `GET /extracts`, `GET /replicats` | `GET /sources` |
| Status | `GET /extracts/{name}` | `GET /sources/{name}` |
| Lag | `POST …/{name}/command` with `GETLAG` | `GET /sources/{name}/info` |
| Ops/min | `POST …/{name}/command` with `STATS` | `GET /sources/{name}/stats` |

## Development

```bash
flutter analyze --no-fatal-infos
flutter test        # needs openssl for the TLS tests
dart run build_runner build --delete-conflicting-outputs   # after changing OggConfig
```
