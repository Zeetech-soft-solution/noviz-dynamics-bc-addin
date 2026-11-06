# Noviz AI Agent for Business Central

AL extension (AppSource add-in) that brings the Noviz AI agent into Microsoft Dynamics 365 Business Central.
Customers install it from Microsoft AppSource, buy their Noviz AI key on noviz.in, and an administrator
pastes the key into **Noviz AI Setup** once; from then on it works for every user in that environment.
See `docs/APPSOURCE.md` for publishing.

## How it works

1. The user asks a question on the **Noviz AI** page (chat control add-in).
2. `Noviz AI Relay Client` posts it to the relay (`POST /v1/agent/turn`).
3. The relay answers with a call spec (`get_list`, `get_doc`, `create_doc`, `update_doc`) that uses
   Business Central table and field names.
4. `Noviz AI Call Executor` runs it **inside Business Central as the signed-in user** (RecordRef),
   so Business Central permissions always apply. No OAuth or Entra app is needed.
5. The result goes back (`POST /v1/agent/turn/continue`) until the relay returns the final reply.

## Repository layout (Microsoft AL-Go style)

| Path | Contents |
|------|----------|
| `app/` | The extension: `app.json`, `AppSourceCop.json`, `src/`, `logo/`, `.vscode/` (open `noviz-bc.code-workspace`) |
| `app/src/setup` | Setup table and page (relay URL, API key in IsolatedStorage, on/off) |
| `app/src/relay` | Relay client, call executor, write runner, field helper, document lines/actions |
| `app/src/chat`, `app/src/controladdin` | Chat page and its JavaScript/CSS UI |
| `app/src/rolecenters` | "Noviz AI" in the home page menu of the standard Role Centers |
| `app/src/permissions` | `NVZ Noviz AI - User` and `NVZ Noviz AI - Admin` permission sets |
| `app/src/install` | Install codeunit |
| `scripts/build.ps1` | Builds either package (below) into `build/` |
| `docs/`, `marketplace/` | AppSource notes, listing screenshots |

## Two packages from one source

| Command | Package | Object IDs | Installed by |
|---------|---------|-----------|--------------|
| `./scripts/build.ps1 -Target AppSource` | Marketplace (sign before upload) | 73725075..73725124, affix NVZ | Customer, from AppSource |
| `./scripts/build.ps1 -Target Private` | Direct upload, own app ID | 50100..50149 | Admin, Extension Management > Upload Extension |

Business Central accepts a direct upload to a Production environment only with per-tenant IDs (50000..99999),
which is why the private package is renumbered at build time; `app/` always holds the AppSource identity.

## Develop and test

1. VS Code with the AL Language extension.
2. Open `noviz-bc.code-workspace`; set your sandbox in `app/.vscode/launch.json` (`environmentName`).
3. `AL: Download Symbols`, then F5 (sign in with the sandbox admin account).
4. In Business Central: **Extension Management** > choose the Noviz AI Agent name > turn on **Allow HttpClient Requests**.
5. **Set up** on the extension (or search "Noviz AI Setup"): paste the Noviz AI key from noviz.in. It is checked with the
   relay and Noviz AI switches on for every user (the `NVZ Noviz AI - User` set is part of D365 BASIC via a
   permission set extension). Optional: Company Policy rows (sent to the relay on close or with Send Company Policy).
6. **Open Noviz AI**.

## Before AppSource submission (pending)

- Done: object ID range 73725075..73725124 and affix NVZ (AppSourceCop clean).
- Code-signing certificate to sign the `.app`.
- `applicationInsightsConnectionString` (telemetry), translations, screenshots.
- Relay side: the Business Central connector (`/bc-api`) on `@noviz/core`.
