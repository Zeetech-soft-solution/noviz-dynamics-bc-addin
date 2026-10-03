namespace Zeetech.NovizAI;

codeunit 50104 "Noviz AI Install"
{
    Subtype = Install;

    trigger OnInstallAppPerCompany()
    var
        Setup: Record "Noviz AI Setup";
    begin
        Setup.GetOrCreate();
    end;
}
