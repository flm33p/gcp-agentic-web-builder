# Security Policy

## Supported Branches & Versions

| Branch | Status | Security Updates |
| :--- | :--- | :--- |
| `main` | Production (Protected + WIF OIDC CD) | Actively maintained |
| `develop` | Integration / Staging | Actively maintained |

## Security Architecture Highlights

This repository follows a **Zero-Bearer, Least-Privilege, Fail-Closed** security model documented in detail in [`docs/SECURITY_AND_THREAT_MODEL.md`](docs/SECURITY_AND_THREAT_MODEL.md):
- **Closed Backend (`awb-backend`)**: No `allUsers` invoker on Cloud Run; every Admin, SSR, Scheduler, and MCP request requires valid Google Cloud Run IAM / OIDC identity tokens (`roles/run.invoker`).
- **Zero Static Keys**: GitHub Actions deploys via Workload Identity Federation (OIDC) pinned to `refs/heads/main`; GCS V4 Signed URLs use IAM Credentials `signBlob` without exported JSON service account keys.
- **Secret Vault**: Runtime AI and integration credentials are encrypted at rest in Firestore using `AES-256-GCM` (`PBKDF2-HMAC-SHA256`, 120,000 iterations, 96-bit nonce, AAD) and are never returned in plaintext or masked previews over any API.
- **WebAuthn Passkeys**: Ed25519 signing keys derived via `HKDF-SHA256`, strict CBOR verification (`UP+UV+AT`), atomic single-use Firestore challenges, and `__Host-awb_session` `HttpOnly; SameSite=Strict` cookies with `X-Requested-With` CSRF protection.
- **Runtime AI & Web Defenses**: Two-stage prompt injection guardrails (`<allowed_task>`), output credential scrubbing, Rust `nh3` HTML5 sanitization, strict SSRF filtering in `SafeWebContextService`, and `demo-isolated-vpc` egress denial for the public `builder.` demo.

## Reporting a Vulnerability

If you discover a security vulnerability, **please do not open a public GitHub Issue** with exploit details or reproduction payloads.

1. Use **GitHub Private Vulnerability Reporting** (`Security` tab → `Report a vulnerability`) on `flm33p/gcp-agentic-web-builder`, or contact the repository maintainer directly via GitHub profile channels.
2. Include:
   - Affected component (`backend`, `web_engine`, `admin_panel`, `infra`, or `ci-cd`).
   - Clear reproduction steps or proof of concept.
   - Potential impact and any suggested remediation.
3. You will receive an acknowledgement within **72 hours**, and verified issues will be patched on `develop` and promoted to `main` via the full DevSecOps CI pipeline (`Gitleaks`, `Bandit`, `pip-audit`, `Trivy`, `Pytest`).
