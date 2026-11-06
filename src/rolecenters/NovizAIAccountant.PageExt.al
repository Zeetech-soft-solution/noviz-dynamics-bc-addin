namespace Zeetech.NovizAI;

using Microsoft.Finance.RoleCenters;

pageextension 73725077 "NVZ Noviz AI Accountant" extends "Accountant Role Center"
{
    actions
    {
        addlast(Embedding)
        {
            action(NVZNovizAI)
            {
                ApplicationArea = All;
                Caption = 'Noviz AI';
                Image = Sparkle;
                RunObject = page "NVZ Noviz AI Chat";
                ToolTip = 'Opens Noviz AI: ask about your Business Central data in plain language.';
            }
        }
    }
}
