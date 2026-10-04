namespace Zeetech.NovizAI;

using Microsoft.Finance.RoleCenters;

pageextension 50102 "Noviz AI Accountant" extends "Accountant Role Center"
{
    actions
    {
        addlast(Embedding)
        {
            action(NovizAI)
            {
                ApplicationArea = All;
                Caption = 'Noviz AI';
                Image = Sparkle;
                RunObject = page "Noviz AI Chat";
                ToolTip = 'Opens Noviz AI: ask about your Business Central data in plain language.';
            }
        }
    }
}
