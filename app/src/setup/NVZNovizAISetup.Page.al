namespace Zeetech.NovizAI;

/// <summary>
/// Noviz AI Setup, as the ERPNext app's Noviz AI Settings: the administrator
/// pastes the key bought on noviz.in once, and Noviz AI works for every user
/// and company in this environment. Company Policy is sent to the relay when
/// the page is closed after a change (and with Send Company Policy).
/// </summary>
page 73725075 "NVZ Noviz AI Setup"
{
    Caption = 'Noviz AI Setup';
    PageType = Card;
    SourceTable = "NVZ Noviz AI Setup";
    ApplicationArea = All;
    UsageCategory = Administration;
    InsertAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(Connection)
            {
                Caption = 'Connection';

                field(ApiKey; ApiKeyInput)
                {
                    ApplicationArea = All;
                    Caption = 'Noviz AI Key';
                    ExtendedDatatype = Masked;
                    ToolTip = 'Specifies your Noviz AI key from your noviz.in account. Paste it once: it applies to every user and company in this environment. It is stored securely and is not shown again.';

                    trigger OnValidate()
                    begin
                        SaveKey();
                    end;
                }
                field(KeyStatus; KeyStatusText)
                {
                    ApplicationArea = All;
                    Caption = 'Key Status';
                    Editable = false;
                    ToolTip = 'Specifies whether a Noviz AI key is saved.';
                }
                field(Enabled; Rec.Enabled)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies whether Noviz AI is switched on for every user in this environment. It switches on when a key is saved.';
                }
                field("Relay Base URL"; Rec."Relay Base URL")
                {
                    ApplicationArea = All;
                    Importance = Additional;
                    ToolTip = 'Specifies the address of the Noviz AI relay. Keep the default unless Noviz support gives you a different one.';
                }
            }
            part(Policies; "NVZ Noviz AI Policies")
            {
                ApplicationArea = All;
                Caption = 'Company Policy';
            }
            group(Help)
            {
                Caption = 'Before you start';
                InstructionalText = 'Noviz AI calls the relay over the internet. An administrator allows that once: in Extension Management, choose the Noviz AI Agent name and turn on Allow HttpClient Requests. Then paste your Noviz AI key from noviz.in above.';
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(TestConnection)
            {
                ApplicationArea = All;
                Caption = 'Test Connection';
                Image = TestFile;
                ToolTip = 'Checks that Business Central reaches the Noviz AI relay and that the relay accepts the key.';

                trigger OnAction()
                var
                    RelayClient: Codeunit "NVZ Noviz AI Relay Client";
                    ErrorText: Text;
                begin
                    if RelayClient.TestConnection(ErrorText) then
                        Message(ConnectionOkMsg)
                    else
                        Message(ConnectionFailedMsg, ErrorText);
                end;
            }
            action(SendPolicy)
            {
                ApplicationArea = All;
                Caption = 'Send Company Policy';
                Image = SendTo;
                ToolTip = 'Sends the Company Policy rows to Noviz AI now. This also happens when you close this page after a change.';

                trigger OnAction()
                begin
                    if SyncPolicies(true) then
                        Message(PolicySentMsg);
                end;
            }
            action(OpenChat)
            {
                ApplicationArea = All;
                Caption = 'Open Noviz AI';
                Image = Comment;
                RunObject = page "NVZ Noviz AI Chat";
                ToolTip = 'Opens the Noviz AI chat.';
            }
            action(GetKey)
            {
                ApplicationArea = All;
                Caption = 'Get a Noviz AI Key';
                Image = Web;
                ToolTip = 'Opens noviz.in, where you buy Noviz AI and find your key.';

                trigger OnAction()
                begin
                    Hyperlink(GetKeyUrlTok);
                end;
            }
        }
        area(Promoted)
        {
            actionref(TestConnection_Promoted; TestConnection) { }
            actionref(SendPolicy_Promoted; SendPolicy) { }
            actionref(OpenChat_Promoted; OpenChat) { }
            actionref(GetKey_Promoted; GetKey) { }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.GetOrCreate();
        UpdateKeyStatus();
        PolicyFingerprintAtOpen := PolicyFingerprint();
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    begin
        if PolicyFingerprint() <> PolicyFingerprintAtOpen then
            SyncPolicies(false);
        exit(true);
    end;

    local procedure SaveKey()
    var
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        ErrorText: Text;
    begin
        Rec.SetApiKey(ApiKeyInput);
        ApiKeyInput := '';
        UpdateKeyStatus();
        if not Rec.HasApiKey() then
            exit;
        Rec.Validate(Enabled, true);
        Rec.Modify(true);
        Commit();
        if RelayClient.TestConnection(ErrorText) then begin
            SyncPolicies(false);
            Message(KeySavedMsg);
        end else
            Message(KeySavedNotConnectedMsg, ErrorText);
    end;

    local procedure SyncPolicies(ShowError: Boolean): Boolean
    var
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        ErrorText: Text;
    begin
        if RelayClient.SyncPolicies(ErrorText) then begin
            PolicyFingerprintAtOpen := PolicyFingerprint();
            exit(true);
        end;
        if ShowError then
            Message(PolicyNotSentMsg, ErrorText);
        exit(false);
    end;

    /// <summary>All Company Policy rows as one text, to tell whether they changed while the page was open.</summary>
    local procedure PolicyFingerprint(): Text
    var
        Policy: Record "NVZ Noviz AI Module Policy";
        Fingerprint: TextBuilder;
    begin
        if Policy.FindSet() then
            repeat
                Fingerprint.Append(Format(Policy.Module.AsInteger()) + '|' + Policy."Strict Policy" + '|' + Policy."Warning Policy" + '||');
            until Policy.Next() = 0;
        exit(Fingerprint.ToText());
    end;

    local procedure UpdateKeyStatus()
    begin
        if Rec.HasApiKey() then
            KeyStatusText := KeySavedTxt
        else
            KeyStatusText := KeyMissingTxt;
    end;

    var
        ApiKeyInput: Text;
        KeyStatusText: Text;
        PolicyFingerprintAtOpen: Text;
        KeySavedTxt: Label 'Saved';
        KeyMissingTxt: Label 'Not set';
        GetKeyUrlTok: Label 'https://noviz.in/product-business-central.html', Locked = true;
        ConnectionOkMsg: Label 'Connected to the Noviz AI relay, and the key is accepted.';
        ConnectionFailedMsg: Label 'Could not connect to Noviz AI: %1', Comment = '%1 = error details';
        KeySavedMsg: Label 'The key is saved and accepted. Noviz AI is on for every user in this environment.';
        KeySavedNotConnectedMsg: Label 'The key is saved, but Noviz AI could not use it yet: %1', Comment = '%1 = error details';
        PolicySentMsg: Label 'Company Policy sent to Noviz AI.';
        PolicyNotSentMsg: Label 'Company Policy could not be sent to Noviz AI: %1', Comment = '%1 = error details';
}
