namespace Zeetech.NovizAI;

/// <summary>Lets an administrator set up Noviz AI (relay URL, API key, on/off) and use it.</summary>
permissionset 73725076 "NVZ Noviz AI - Admin"
{
    Caption = 'Noviz AI - Admin';
    Assignable = true;
    IncludedPermissionSets = "NVZ Noviz AI - User";
    Permissions =
        tabledata "NVZ Noviz AI Setup" = RIMD,
        page "NVZ Noviz AI Setup" = X,
        codeunit "NVZ Noviz AI Install" = X;
}
