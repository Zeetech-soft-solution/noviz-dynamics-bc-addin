namespace Zeetech.NovizAI;

/// <summary>
/// One setup record per environment (all companies share it, as they share
/// one Noviz AI key): where the relay is and whether Noviz AI is on.
/// The relay key is not stored in this table; it lives in isolated storage
/// (see SetApiKey / GetApiKey), so it never appears in exports or table data.
/// </summary>
table 73725075 "NVZ Noviz AI Setup"
{
    Caption = 'Noviz AI Setup';
    DataClassification = CustomerContent;
    DataPerCompany = false;

    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            Caption = 'Primary Key';
            DataClassification = SystemMetadata;
        }
        field(2; "Relay Base URL"; Text[250])
        {
            Caption = 'Relay URL';
            DataClassification = CustomerContent;
        }
        field(3; Enabled; Boolean)
        {
            Caption = 'Enabled';
            DataClassification = CustomerContent;
        }
        field(4; "Policy Document"; Text[250])
        {
            Caption = 'Policy Document';
            DataClassification = CustomerContent;
        }
        field(5; "Policy Document Uploaded"; DateTime)
        {
            Caption = 'Policy Document Uploaded';
            DataClassification = CustomerContent;
        }
    }

    keys
    {
        key(PK; "Primary Key")
        {
            Clustered = true;
        }
    }

    var
        ApiKeyStorageKeyTok: Label 'NovizAI-RelayApiKey', Locked = true;
        DefaultRelayUrlTok: Label 'https://noviz.in/bc-api', Locked = true;

    procedure GetOrCreate()
    begin
        Rec.Reset();
        if not Rec.Get() then begin
            Rec.Init();
            Rec."Relay Base URL" := DefaultRelayUrlTok;
            Rec.Insert();
        end;
    end;

    procedure DefaultRelayUrl(): Text
    begin
        exit(DefaultRelayUrlTok);
    end;

    procedure SetApiKey(NewKey: SecretText)
    begin
        if NewKey.IsEmpty() then begin
            if IsolatedStorage.Contains(ApiKeyStorageKeyTok, DataScope::Module) then
                IsolatedStorage.Delete(ApiKeyStorageKeyTok, DataScope::Module);
            exit;
        end;
        IsolatedStorage.Set(ApiKeyStorageKeyTok, NewKey, DataScope::Module);
    end;

    procedure HasApiKey(): Boolean
    begin
        exit(IsolatedStorage.Contains(ApiKeyStorageKeyTok, DataScope::Module));
    end;

    procedure GetApiKey(var ApiKey: SecretText): Boolean
    begin
        if not HasApiKey() then
            exit(false);
        exit(IsolatedStorage.Get(ApiKeyStorageKeyTok, DataScope::Module, ApiKey));
    end;
}
