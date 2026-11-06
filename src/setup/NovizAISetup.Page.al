namespace Zeetech.NovizAI;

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

                field("Relay Base URL"; Rec."Relay Base URL")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the address of the Noviz AI relay. Keep the default unless Noviz support gives you a different one.';
                }
                field(ApiKey; ApiKeyInput)
                {
                    ApplicationArea = All;
                    Caption = 'API Key';
                    ExtendedDatatype = Masked;
                    Importance = Additional;
                    ToolTip = 'Specifies a relay key from Noviz support. Not needed normally: Activate registers this environment and saves its key automatically. The key is stored securely and is not shown again.';

                    trigger OnValidate()
                    begin
                        Rec.SetApiKey(ApiKeyInput);
                        ApiKeyInput := '';
                        UpdateKeyStatus();
                    end;
                }
                field(KeyStatus; KeyStatusText)
                {
                    ApplicationArea = All;
                    Caption = 'API Key Status';
                    Editable = false;
                    ToolTip = 'Specifies whether an API key is saved.';
                }
                field(Enabled; Rec.Enabled)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies whether Noviz AI is switched on for this company.';
                }
            }
            group(Help)
            {
                Caption = 'Before you start';
                InstructionalText = 'Noviz AI calls the relay over the internet. An administrator must allow that once: open Extension Management, select Noviz AI Agent, choose Configure, and turn on Allow HttpClient Requests. Then choose Activate on this page.';
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Activate)
            {
                ApplicationArea = All;
                Caption = 'Activate';
                Image = Approve;
                ToolTip = 'Registers this Business Central environment with Noviz AI, saves its relay key and switches Noviz AI on.';

                trigger OnAction()
                var
                    RelayClient: Codeunit "NVZ Noviz AI Relay Client";
                    ErrorText: Text;
                begin
                    if not RelayClient.Register(ErrorText) then
                        Error(ActivationFailedErr, ErrorText);
                    Rec.Get();
                    Rec.Validate(Enabled, true);
                    Rec.Modify(true);
                    UpdateKeyStatus();
                    CurrPage.Update(false);
                    Message(ActivatedMsg);
                end;
            }
            action(TestConnection)
            {
                ApplicationArea = All;
                Caption = 'Test Connection';
                Image = TestFile;
                ToolTip = 'Checks that Business Central can reach the Noviz AI relay with this key.';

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
            action(OpenChat)
            {
                ApplicationArea = All;
                Caption = 'Open Noviz AI';
                Image = Comment;
                RunObject = page "NVZ Noviz AI Chat";
                ToolTip = 'Opens the Noviz AI chat.';
            }
        }
        area(Promoted)
        {
            actionref(Activate_Promoted; Activate) { }
            actionref(TestConnection_Promoted; TestConnection) { }
            actionref(OpenChat_Promoted; OpenChat) { }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.GetOrCreate();
        UpdateKeyStatus();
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
        KeySavedTxt: Label 'Saved';
        KeyMissingTxt: Label 'Not set';
        ConnectionOkMsg: Label 'Connected to the Noviz AI relay.';
        ConnectionFailedMsg: Label 'Could not connect to the Noviz AI relay: %1', Comment = '%1 = error details';
        ActivatedMsg: Label 'Noviz AI is activated for this environment. Users with a Noviz AI licence can now open Noviz AI.';
        ActivationFailedErr: Label 'Noviz AI could not be activated: %1', Comment = '%1 = error details';
}
