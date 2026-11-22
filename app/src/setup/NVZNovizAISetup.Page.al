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
            group(PolicyDocument)
            {
                Caption = 'Company Policy Document';

                field("Policy Document"; Rec."Policy Document")
                {
                    ApplicationArea = All;
                    Editable = false;
                    ToolTip = 'Specifies the policy document the Company Policy below was read from. Use Upload Policy Document to replace it.';
                }
                field("Policy Document Uploaded"; Rec."Policy Document Uploaded")
                {
                    ApplicationArea = All;
                    Editable = false;
                    ToolTip = 'Specifies when the policy document was uploaded.';
                }
            }
            part(Policies; "NVZ Noviz AI Policies")
            {
                ApplicationArea = All;
                Caption = 'Company Policy';
            }
            part(Users; "NVZ Noviz AI Users")
            {
                ApplicationArea = All;
                Caption = 'Noviz AI Users';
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
            action(UploadPolicyDocument)
            {
                ApplicationArea = All;
                Caption = 'Upload Policy Document';
                Image = Import;
                ToolTip = 'Reads the company''s policy from a Word (.docx) or PDF document and replaces the Company Policy rows with its rules, for you to review. They apply when you close this page, or with Send Company Policy.';

                trigger OnAction()
                begin
                    ReadPolicyDocument();
                end;
            }
            action(PolicyDocuments)
            {
                ApplicationArea = All;
                Caption = 'Policy Documents';
                Image = Documents;
                RunObject = page "NVZ Noviz AI Policy Documents";
                ToolTip = 'Opens the company''s policy documents (Word or PDF) per module and Common, several per module. Noviz AI searches them when a task needs the company''s policy or procedure.';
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
            action(SendUsers)
            {
                ApplicationArea = All;
                Caption = 'Send Noviz AI Users';
                Image = Users;
                ToolTip = 'Sends the Noviz AI Users list to Noviz AI now. Only the users on the list can then use Noviz AI, up to the users in your subscription. This also happens when you close this page after a change.';

                trigger OnAction()
                begin
                    if SyncUsers(true) then
                        Message(UsersSentMsg);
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
            actionref(PolicyDocuments_Promoted; PolicyDocuments) { }
            actionref(UploadPolicyDocument_Promoted; UploadPolicyDocument) { }
            actionref(SendPolicy_Promoted; SendPolicy) { }
            actionref(SendUsers_Promoted; SendUsers) { }
            actionref(OpenChat_Promoted; OpenChat) { }
            actionref(GetKey_Promoted; GetKey) { }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.GetOrCreate();
        UpdateKeyStatus();
        PolicyFingerprintAtOpen := PolicyFingerprint();
        UsersFingerprintAtOpen := UsersFingerprint();
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    begin
        if PolicyFingerprint() <> PolicyFingerprintAtOpen then
            SyncPolicies(false);
        // A list the relay refuses (more users than the subscription allows)
        // is shown: the page stays open so the administrator can fix it.
        if UsersFingerprint() <> UsersFingerprintAtOpen then
            exit(SyncUsers(true));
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

    local procedure ReadPolicyDocument()
    var
        Policy: Record "NVZ Noviz AI Module Policy";
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        Document: InStream;
        FileName: Text;
        ReadPolicies: JsonArray;
        ItemTok: JsonToken;
        ErrorText: Text;
    begin
        if not UploadIntoStream(UploadTitleTxt, '', DocumentFilterTxt, FileName, Document) then
            exit;
        if not RelayClient.ExtractPolicies(FileName, Document, ReadPolicies, ErrorText) then
            Error(PolicyNotReadErr, ErrorText);
        if not Policy.IsEmpty() then
            if not Confirm(ReplacePolicyQst, false, ReadPolicies.Count(), FileName) then
                exit;
        Policy.DeleteAll();
        foreach ItemTok in ReadPolicies do
            if Policy.SetModuleFromRelayName(Executor().GetText(ItemTok.AsObject(), 'module')) then begin
                Policy."Strict Policy" := CopyStr(Executor().GetText(ItemTok.AsObject(), 'strict_policy'), 1, MaxStrLen(Policy."Strict Policy"));
                Policy."Warning Policy" := CopyStr(Executor().GetText(ItemTok.AsObject(), 'warning_policy'), 1, MaxStrLen(Policy."Warning Policy"));
                Policy.Insert();
            end;
        Rec.Get();
        Rec."Policy Document" := CopyStr(FileName, 1, MaxStrLen(Rec."Policy Document"));
        Rec."Policy Document Uploaded" := CurrentDateTime();
        Rec.Modify();
        CurrPage.Update(false);
        Message(PolicyReadMsg, ReadPolicies.Count(), FileName);
    end;

    local procedure Executor(): Codeunit "NVZ Noviz AI Call Executor"
    var
        CallExecutor: Codeunit "NVZ Noviz AI Call Executor";
    begin
        exit(CallExecutor);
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

    local procedure SyncUsers(ShowError: Boolean): Boolean
    var
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        ErrorText: Text;
    begin
        if RelayClient.SyncUsers(ErrorText) then begin
            UsersFingerprintAtOpen := UsersFingerprint();
            exit(true);
        end;
        if ShowError then
            Message(UsersNotSentMsg, ErrorText);
        exit(false);
    end;

    /// <summary>All Noviz AI Users rows as one text, to tell whether they changed while the page was open.</summary>
    local procedure UsersFingerprint(): Text
    var
        NovizUser: Record "NVZ Noviz AI User";
        Fingerprint: TextBuilder;
    begin
        if NovizUser.FindSet() then
            repeat
                Fingerprint.Append(Format(NovizUser."User Security ID") + '|');
            until NovizUser.Next() = 0;
        exit(Fingerprint.ToText());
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
        UsersFingerprintAtOpen: Text;
        KeySavedTxt: Label 'Saved';
        KeyMissingTxt: Label 'Not set';
        GetKeyUrlTok: Label 'https://noviz.in/product-business-central.html', Locked = true;
        ConnectionOkMsg: Label 'Connected to the Noviz AI relay, and the key is accepted.';
        ConnectionFailedMsg: Label 'Could not connect to Noviz AI: %1', Comment = '%1 = error details';
        KeySavedMsg: Label 'The key is saved and accepted. Noviz AI is on for every user in this environment.';
        KeySavedNotConnectedMsg: Label 'The key is saved, but Noviz AI could not use it yet: %1', Comment = '%1 = error details';
        PolicySentMsg: Label 'Company Policy sent to Noviz AI.';
        UploadTitleTxt: Label 'Upload Policy Document';
        DocumentFilterTxt: Label 'Word or PDF (*.docx;*.pdf)|*.docx;*.pdf', Locked = true;
        PolicyNotReadErr: Label 'The policy could not be read from this document: %1', Comment = '%1 = error details';
        ReplacePolicyQst: Label 'Replace the current Company Policy with the %1 modules read from %2?', Comment = '%1 = number of modules, %2 = file name';
        PolicyReadMsg: Label '%1 modules of rules were read from %2. Review them below; they apply when you close this page.', Comment = '%1 = number of modules, %2 = file name';
        UsersSentMsg: Label 'Noviz AI Users sent to Noviz AI. Only these users can use Noviz AI.';
        UsersNotSentMsg: Label 'The Noviz AI Users could not be sent to Noviz AI: %1', Comment = '%1 = error details';
        PolicyNotSentMsg: Label 'Company Policy could not be sent to Noviz AI: %1', Comment = '%1 = error details';
}
