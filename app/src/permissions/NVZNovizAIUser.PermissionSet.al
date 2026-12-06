namespace Zeetech.NovizAI;

/// <summary>
/// Lets a user use the Noviz AI chat. The agent can only read or change the
/// Business Central data this user's own permission sets already allow.
/// </summary>
permissionset 73725075 "NVZ Noviz AI - User"
{
    Caption = 'Noviz AI - User';
    Assignable = true;
    Permissions =
        tabledata "NVZ Noviz AI Setup" = R,
        table "NVZ Noviz AI Setup" = X,
        page "NVZ Noviz AI Chat" = X,
        codeunit "NVZ Noviz AI Relay Client" = X,
        codeunit "NVZ Noviz AI Call Executor" = X,
        codeunit "NVZ Noviz AI Write Runner" = X,
        codeunit "NVZ Noviz AI Field Helper" = X,
        codeunit "NVZ Noviz AI Document Lines" = X,
        codeunit "NVZ Noviz AI Document Actions" = X,
        codeunit "NVZ Noviz AI Doc Workflow" = X,
        codeunit "NVZ Noviz AI Report Runner" = X,
        codeunit "NVZ Noviz AI Setup Register" = X,
        codeunit "NVZ Noviz AI Support" = X,
        codeunit "NVZ Noviz AI Doc Activity" = X,
        codeunit "NVZ Noviz AI Aggregate" = X,
        codeunit "NVZ Noviz AI Form Reader" = X,
        table "NVZ Noviz AI Group Buffer" = X;
}
