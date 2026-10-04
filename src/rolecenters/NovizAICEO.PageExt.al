namespace Zeetech.NovizAI;

using Microsoft.RoleCenters;

pageextension 50107 "Noviz AI CEO" extends "CEO and President Role Center"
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
