namespace Zeetech.NovizAI;

page 73725076 "NVZ Noviz AI Chat"
{
    Caption = 'Noviz AI';
    PageType = Card;
    ApplicationArea = All;
    UsageCategory = Tasks;
    Editable = false;
    InsertAllowed = false;
    DeleteAllowed = false;
    ModifyAllowed = false;
    LinksAllowed = false;

    layout
    {
        area(Content)
        {
            usercontrol(Chat; "NVZ Noviz AI Chat")
            {
                ApplicationArea = All;

                trigger ControlReady()
                var
                    RelayClient: Codeunit "NVZ Noviz AI Relay Client";
                    NotReadyText: Text;
                begin
                    CurrPage.Chat.ShowWelcome(WelcomeTxt);
                    // Not set up yet: say so before anyone types (as the ERPNext app's chat does).
                    if not RelayClient.IsReady(NotReadyText) then begin
                        CurrPage.Chat.AddErrorMessage(NotReadyText);
                        exit;
                    end;
                    CurrPage.Chat.SetChatMenu(RelayClient.GetChatMenu());
                end;

                trigger SendPrompt(Prompt: Text)
                begin
                    HandlePrompt(Prompt);
                end;

                trigger NextPage(Query: Text)
                begin
                    HandleNextPage(Query);
                end;

                trigger NewConversation()
                begin
                    PreviousTurnId := '';
                    Clear(Documents);
                end;

                trigger DownloadReport(ReportSpec: Text)
                var
                    ReportRunner: Codeunit "NVZ Noviz AI Report Runner";
                begin
                    ReportRunner.DownloadPdf(ReportSpec);
                end;

                trigger DownloadDocument(DocumentKey: Integer)
                begin
                    if Documents.ContainsKey(DocumentKey) then
                        DocumentActions.DownloadPdf(Documents.Get(DocumentKey));
                end;

                trigger OpenDocument(DocumentKey: Integer)
                begin
                    if Documents.ContainsKey(DocumentKey) then
                        DocumentActions.Open(Documents.Get(DocumentKey));
                end;

                trigger SupportList(RequestId: Integer)
                var
                    Answer: Text;
                    ErrorText: Text;
                begin
                    SupportAnswer(RequestId, Support.ListTickets(Answer, ErrorText), Answer, ErrorText);
                end;

                trigger SupportRaise(RequestId: Integer; Subject: Text; Description: Text)
                var
                    Answer: Text;
                    ErrorText: Text;
                begin
                    SupportAnswer(RequestId, Support.RaiseTicket(Subject, Description, Answer, ErrorText), Answer, ErrorText);
                end;

                trigger SupportGet(RequestId: Integer; TicketId: Text)
                var
                    Answer: Text;
                    ErrorText: Text;
                begin
                    SupportAnswer(RequestId, Support.GetTicket(TicketId, Answer, ErrorText), Answer, ErrorText);
                end;

                trigger SupportAddPicture(RequestId: Integer; TicketId: Text; PictureBase64: Text; ContentType: Text)
                var
                    Answer: Text;
                    ErrorText: Text;
                begin
                    SupportAnswer(RequestId, Support.AddPicture(TicketId, PictureBase64, ContentType, Answer, ErrorText), Answer, ErrorText);
                end;

                trigger SupportPicture(RequestId: Integer; TicketId: Text; AttachmentId: Text)
                var
                    Picture: JsonObject;
                    PictureBase64: Text;
                    ContentType: Text;
                    ErrorText: Text;
                    Answer: Text;
                begin
                    if not Support.GetPicture(TicketId, AttachmentId, PictureBase64, ContentType, ErrorText) then begin
                        SupportAnswer(RequestId, false, '', ErrorText);
                        exit;
                    end;
                    Picture.Add('base64', PictureBase64);
                    Picture.Add('type', ContentType);
                    Picture.WriteTo(Answer);
                    SupportAnswer(RequestId, true, Answer, '');
                end;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Setup)
            {
                ApplicationArea = All;
                Caption = 'Setup';
                Image = Setup;
                RunObject = page "NVZ Noviz AI Setup";
                ToolTip = 'Opens Noviz AI Setup (Noviz AI key, on or off, Company Policy).';
            }
        }
    }

    local procedure HandlePrompt(Prompt: Text)
    var
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        ReplyText: Text;
        ReplyHtml: Text;
        ErrorText: Text;
    begin
        if Prompt.Trim() = '' then
            exit;
        if RelayClient.Ask(Prompt, PreviousTurnId, ReplyText, ReplyHtml, ErrorText) then begin
            CurrPage.Chat.AddAgentMessage(ReplyText, ReplyHtml);
            AddDocumentActions(RelayClient, ReplyHtml);
        end else
            CurrPage.Chat.AddErrorMessage(ErrorText);
        CurrPage.Chat.SetBusy(false);
    end;

    local procedure HandleNextPage(Query: Text)
    var
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        ReplyText: Text;
        ReplyHtml: Text;
        ErrorText: Text;
    begin
        if RelayClient.NextPage(Query, PreviousTurnId, ReplyText, ReplyHtml, ErrorText) then begin
            CurrPage.Chat.AddAgentMessage(ReplyText, ReplyHtml);
            AddDocumentActions(RelayClient, ReplyHtml);
        end else
            CurrPage.Chat.AddErrorMessage(ErrorText);
        CurrPage.Chat.SetBusy(false);
    end;

    /// <summary>A single-record answer (the relay's card) gets Download PDF and Open buttons for that record.</summary>
    local procedure AddDocumentActions(var RelayClient: Codeunit "NVZ Noviz AI Relay Client"; ReplyHtml: Text)
    var
        RecId: RecordId;
    begin
        if not ReplyHtml.Contains(CardClassTok) then
            exit;
        if not RelayClient.GetLastDocument(RecId) then
            exit;
        LastDocumentKey += 1;
        Documents.Add(LastDocumentKey, RecId);
        CurrPage.Chat.AddDocumentActions(LastDocumentKey, DocumentActions.CanDownloadPdf(RecId));
    end;

    local procedure SupportAnswer(RequestId: Integer; Ok: Boolean; Answer: Text; ErrorText: Text)
    begin
        if Ok then
            CurrPage.Chat.SupportResult(RequestId, true, Answer)
        else
            CurrPage.Chat.SupportResult(RequestId, false, ErrorText);
    end;

    var
        Support: Codeunit "NVZ Noviz AI Support";
        DocumentActions: Codeunit "NVZ Noviz AI Document Actions";
        Documents: Dictionary of [Integer, RecordId];
        LastDocumentKey: Integer;
        CardClassTok: Label 'erp-agent-card', Locked = true;
        PreviousTurnId: Text;
        WelcomeTxt: Label 'Hi! Ask me anything about your Business Central data: sales quotes, sales orders, customers, items or overdue balances.';
}
