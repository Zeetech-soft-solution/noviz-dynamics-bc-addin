# Publishing Noviz AI Agent on Microsoft AppSource

Customers buy Noviz AI on AppSource. Microsoft bills them monthly per user (3% fee) and
Business Central enforces the licence. There is no noviz.in checkout and no key to type:
an administrator chooses **Activate** in Noviz AI Setup, the add-in registers its
environment with the relay (`POST /bc/register`) and stores the returned key.

## 1. Registrations (before the final build)

| What | How | Where it goes |
|------|-----|---------------|
| Affix | Email d365val@microsoft.com: partner ID, publisher name "Zeetech Soft Solution" (Partner ID 7169498, publisher ID noviz-ai), 3 to 5 three-letter suggestions (e.g. NVZ) | `AppSourceCop.json` `mandatoryAffixes`; turn AppSourceCop back on in `.vscode/settings.json` |
| Object ID range | Request the AppSource range (70,000,000+) through Partner Center | `app.json` `idRanges` and every object ID (now 50100..50104, placeholders) |
| Code-signing certificate | Buy an Authenticode (OV) certificate (Sectigo, DigiCert, ...) | Sign the `.app` with `signtool` before upload; the .pfx never goes in git |

## 2. Offer in Partner Center

Marketplace offers > New offer > **Dynamics 365 Business Central**.

- **Properties / listing:** name, description, screenshots, privacy (`https://noviz.in/privacy.html`,
  with a Business Central section: what data leaves BC, where it goes, retention), terms, support.
- **Plan:** "Sell through Microsoft", monthly, per user. Copy the plan's **Service ID / plan GUID**:
  it goes in the entitlement below.
- **Technical configuration:** upload the signed `.app` (and any library apps).
- **Testing notes for Microsoft:** a sandbox walkthrough: install, Extension Management > Configure >
  Allow HttpClient Requests, Noviz AI Setup > Activate, then sample questions.

## 3. Licence enforcement (entitlements)

Add `src/licensing/NovizAI.Entitlement.al` once the plan GUID exists. Entitlements only take effect for
the AppSource-installed app, so sandbox testing before that is unaffected.

```al
namespace Zeetech.NovizAI;

entitlement "Noviz AI - Per User"
{
    Type = PerUserServicePlan;
    Id = '<plan GUID from Partner Center>';
    ObjectEntitlements = "Noviz AI - User";
}

// Administrators set the add-in up without a user licence.
entitlement "Noviz AI - Admin (Delegated)"
{
    Type = Role;
    RoleType = Delegated;
    Id = '00000000-0000-0000-0000-000000000007';
    ObjectEntitlements = "Noviz AI - Admin";
}
```

Check the exact admin role IDs against Microsoft's current entitlement documentation before submitting.

## 4. Relay side

- Each environment gets one tenant with `external_ref = bc:<Entra tenant>:<environment>`.
- Its starting monthly token budget comes from the platform setting
  `bc_registration_monthly_token_budget` (default 1,000,000). Raise a customer's budget
  (tenant `monthly_token_budget`) once they appear in Partner Center's sales report.
- An environment that is already registered is refused (no new key); support issues a new key
  from the admin console if one is ever lost.

## 5. Before submitting

- Run Microsoft's validation (BcContainerHelper `Run-AlValidation`) against the current and next BC versions.
- AI notice in the chat ("AI-generated, check before acting"); write actions ask for confirmation.
- Translations (`Translations/*.xlf`), telemetry (`applicationInsightsConnectionString`).
