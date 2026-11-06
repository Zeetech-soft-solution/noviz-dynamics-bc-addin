namespace Zeetech.NovizAI;

using Microsoft.Finance.RoleCenters;

pageextension 73725075 "NVZ Noviz AI Business Mgr" extends "Business Manager Role Center"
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
