namespace Zeetech.NovizAI;

/// <summary>
/// Lets a user use the Noviz AI chat. The agent can only read or change the
/// Business Central data this user's own permission sets already allow.
/// </summary>
permissionset 50100 "Noviz AI - User"
{
    Caption = 'Noviz AI - User';
    Assignable = true;
    Permissions =
        tabledata "Noviz AI Setup" = R,
        table "Noviz AI Setup" = X,
        page "Noviz AI Chat" = X,
        codeunit "Noviz AI Relay Client" = X,
        codeunit "Noviz AI Call Executor" = X,
        codeunit "Noviz AI Write Runner" = X,
        codeunit "Noviz AI Field Helper" = X,
        codeunit "Noviz AI Document Lines" = X,
        codeunit "Noviz AI Document Actions" = X;
}
