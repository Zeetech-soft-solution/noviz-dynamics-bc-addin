namespace Zeetech.NovizAI;

/// <summary>
/// Company policy for the agent, per area: rules it must keep (strict, it
/// refuses when a request breaks one) and rules it flags (warning, it goes
/// ahead and points them out). One set per environment, like the relay key.
/// Business Central holds the rows; the relay gets the full set whenever an
/// administrator saves them (POST /v1/agent/policies), as in the ERPNext app.
/// </summary>
table 73725076 "NVZ Noviz AI Module Policy"
{
    Caption = 'Noviz AI Company Policy';
    DataClassification = CustomerContent;
    DataPerCompany = false;
    LookupPageId = "NVZ Noviz AI Policies";
    DrillDownPageId = "NVZ Noviz AI Policies";

    fields
    {
        field(1; Module; Enum "NVZ Noviz AI Policy Module")
        {
            Caption = 'Module';
            DataClassification = CustomerContent;
        }
        field(2; "Strict Policy"; Text[2048])
        {
            Caption = 'Strict (must refuse if violated)';
            DataClassification = CustomerContent;
        }
        field(3; "Warning Policy"; Text[2048])
        {
            Caption = 'Warning (proceed, but flag it)';
            DataClassification = CustomerContent;
        }
    }

    keys
    {
        key(PK; Module)
        {
            Clustered = true;
        }
    }

    var
        CommonTok: Label 'Common (applies to every module)', Locked = true;
        SellingTok: Label 'Selling', Locked = true;
        BuyingTok: Label 'Buying', Locked = true;
        AccountingTok: Label 'Accounting', Locked = true;
        HrTok: Label 'HR / HRMS', Locked = true;
        InventoryTok: Label 'Stock / Inventory', Locked = true;
        ManufacturingTok: Label 'Manufacturing', Locked = true;
        ProjectsTok: Label 'Projects', Locked = true;
        QualityTok: Label 'Quality', Locked = true;
        SupportTok: Label 'Support', Locked = true;
        AssetsTok: Label 'Assets', Locked = true;
        CrmTok: Label 'CRM', Locked = true;
        UtilitiesTok: Label 'Utilities (calculator, charts, email, notifications)', Locked = true;

    /// <summary>Sets Module from its name in the relay's policy protocol; false when the name is not a known module.</summary>
    procedure SetModuleFromRelayName(RelayName: Text): Boolean
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"NVZ Noviz AI Policy Module".Ordinals() do begin
            Module := Enum::"NVZ Noviz AI Policy Module".FromInteger(Ordinal);
            if RelayModuleName() = RelayName then
                exit(true);
        end;
        exit(false);
    end;

    /// <summary>The module's name in the relay's policy protocol.</summary>
    procedure RelayModuleName(): Text
    begin
        case Module of
            Module::Common:
                exit(CommonTok);
            Module::Selling:
                exit(SellingTok);
            Module::Buying:
                exit(BuyingTok);
            Module::Accounting:
                exit(AccountingTok);
            Module::HR:
                exit(HrTok);
            Module::Inventory:
                exit(InventoryTok);
            Module::Manufacturing:
                exit(ManufacturingTok);
            Module::Projects:
                exit(ProjectsTok);
            Module::Quality:
                exit(QualityTok);
            Module::Service:
                exit(SupportTok);
            Module::Assets:
                exit(AssetsTok);
            Module::CRM:
                exit(CrmTok);
            Module::Utilities:
                exit(UtilitiesTok);
        end;
    end;
}
