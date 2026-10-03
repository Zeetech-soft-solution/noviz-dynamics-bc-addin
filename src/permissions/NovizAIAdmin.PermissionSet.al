namespace Zeetech.NovizAI;

/// <summary>Lets an administrator set up Noviz AI (relay URL, API key, on/off) and use it.</summary>
permissionset 50101 "Noviz AI - Admin"
{
    Caption = 'Noviz AI - Admin';
    Assignable = true;
    IncludedPermissionSets = "Noviz AI - User";
    Permissions =
        tabledata "Noviz AI Setup" = RIMD,
        page "Noviz AI Setup" = X,
        codeunit "Noviz AI Install" = X;
}
