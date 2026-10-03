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
                    CurrPage.Chat.ShowWelcome(WelcomeTitleTxt, WelcomeSubtitleTxt);
                end;

                trigger SendPrompt(Prompt: Text)
                begin
                    HandlePrompt(Prompt);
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

    var
        PreviousTurnId: Text;
        WelcomeTitleTxt: Label 'Noviz AI';
        WelcomeSubtitleTxt: Label 'Ask about your Business Central data, for example: customers with overdue balances, the latest sales orders, or items low on stock.';
}
