namespace Zeetech.NovizAI;

using Microsoft.Finance.RoleCenters;

pageextension 50100 "Noviz AI Business Mgr" extends "Business Manager Role Center"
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
