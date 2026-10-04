namespace Zeetech.NovizAI;

using Microsoft.RoleCenters;

pageextension 50106 "Noviz AI Small Bus Owner" extends "Small Business Owner RC"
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
