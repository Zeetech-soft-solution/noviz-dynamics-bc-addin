namespace Zeetech.NovizAI;

codeunit 73725079 "NVZ Noviz AI Install"
{
    Subtype = Install;

    trigger OnInstallAppPerCompany()
    var
        Setup: Record "NVZ Noviz AI Setup";
    begin
        Setup.GetOrCreate();
    end;
}
