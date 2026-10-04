# Noviz AI Agent for Business Central

AL extension (AppSource add-in) that brings the Noviz AI agent into Microsoft Dynamics 365 Business Central.
Customers buy it on Microsoft AppSource (Microsoft bills monthly per user). An administrator chooses
**Activate** in **Noviz AI Setup**: the extension registers its environment with the Noviz relay and
stores the relay key itself. See `docs/APPSOURCE.md` for publishing.

## How it works

1. The user asks a question on the **Noviz AI** page (chat control add-in).
2. `Noviz AI Relay Client` posts it to the relay (`POST /v1/agent/turn`).
3. The relay answers with a call spec (`get_list`, `get_doc`, `create_doc`, `update_doc`) that uses
   Business Central table and field names.
4. `Noviz AI Call Executor` runs it **inside Business Central as the signed-in user** (RecordRef),
   so Business Central permissions always apply. No OAuth or Entra app is needed.
5. The result goes back (`POST /v1/agent/turn/continue`) until the relay returns the final reply.

## Layout

| Path | Contents |
|------|----------|
| `src/setup` | Setup table and page (relay URL, API key in IsolatedStorage, on/off) |
| `src/relay` | Relay client, call executor, write runner, field helper |
| `src/chat`, `src/controladdin` | Chat page and its JavaScript/CSS UI |
| `src/rolecenters` | "Noviz AI" in the home page menu of the standard Role Centers |
| `src/permissions` | `Noviz AI - User` and `Noviz AI - Admin` permission sets |
| `src/install` | Install codeunit |

## Develop and test

1. VS Code with the AL Language extension.
2. Set your sandbox name in `.vscode/launch.json` (`environmentName`).
3. `AL: Download Symbols`, then F5 (sign in with the sandbox admin account).
4. In Business Central: **Extension Management** > Noviz AI Agent > Configure > turn on **Allow HttpClient Requests**.
5. Open **Noviz AI Setup**, choose **Activate**, then **Open Noviz AI**.

## Before AppSource submission (pending)

- Object ID range from Microsoft (replace the `50100..50149` placeholder in `app.json` and all objects).
- Affix registration, then set it in `AppSourceCop.json` and turn AppSourceCop back on in `.vscode/settings.json`.
- Code-signing certificate to sign the `.app`.
- `applicationInsightsConnectionString` (telemetry), translations, screenshots.
- Relay side: the Business Central connector (`/bc-api`) on `@noviz/core`.
