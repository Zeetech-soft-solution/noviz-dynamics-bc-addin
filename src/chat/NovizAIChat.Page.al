namespace Zeetech.NovizAI;

page 50101 "Noviz AI Chat"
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
            usercontrol(Chat; "Noviz AI Chat")
            {
                ApplicationArea = All;

                trigger ControlReady()
                begin
                    CurrPage.Chat.ShowWelcome(WelcomeTxt);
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
                RunObject = page "Noviz AI Setup";
                ToolTip = 'Opens Noviz AI Setup (relay key, switch on or off).';
            }
        }
    }

    local procedure HandlePrompt(Prompt: Text)
    var
        RelayClient: Codeunit "Noviz AI Relay Client";
        ReplyText: Text;
        ReplyHtml: Text;
        ErrorText: Text;
    begin
        if Prompt.Trim() = '' then
            exit;
        if RelayClient.Ask(Prompt, PreviousTurnId, ReplyText, ReplyHtml, ErrorText) then
            CurrPage.Chat.AddAgentMessage(ReplyText, ReplyHtml)
        else
            CurrPage.Chat.AddErrorMessage(ErrorText);
        CurrPage.Chat.SetBusy(false);
    end;

    local procedure HandleNextPage(Query: Text)
    var
        RelayClient: Codeunit "Noviz AI Relay Client";
        ReplyText: Text;
        ReplyHtml: Text;
        ErrorText: Text;
    begin
        if RelayClient.NextPage(Query, PreviousTurnId, ReplyText, ReplyHtml, ErrorText) then
            CurrPage.Chat.AddAgentMessage(ReplyText, ReplyHtml)
        else
            CurrPage.Chat.AddErrorMessage(ErrorText);
        CurrPage.Chat.SetBusy(false);
    end;

    var
        PreviousTurnId: Text;
        WelcomeTxt: Label 'Hi! Ask me anything about your Business Central data: sales quotes, sales orders, customers, items or overdue balances.';
}
