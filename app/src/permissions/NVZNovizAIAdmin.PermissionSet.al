namespace Zeetech.NovizAI;

/// <summary>Lets an administrator set up Noviz AI (key, on/off, Company Policy) and use it.</summary>
permissionset 73725076 "NVZ Noviz AI - Admin"
{
    Caption = 'Noviz AI - Admin';
    Assignable = true;
    IncludedPermissionSets = "NVZ Noviz AI - User";
    Permissions =
        tabledata "NVZ Noviz AI Setup" = RIMD,
        tabledata "NVZ Noviz AI Module Policy" = RIMD,
        table "NVZ Noviz AI Module Policy" = X,
        tabledata "NVZ Noviz AI User" = RIMD,
        table "NVZ Noviz AI User" = X,
        page "NVZ Noviz AI Users" = X,
        page "NVZ Noviz AI Setup" = X,
        page "NVZ Noviz AI Policies" = X,
        page "NVZ Noviz AI Policy Documents" = X,
        table "NVZ Noviz AI Policy Doc Buffer" = X,
        codeunit "NVZ Noviz AI Install" = X;
}
