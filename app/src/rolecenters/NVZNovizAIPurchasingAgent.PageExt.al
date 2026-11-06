namespace Zeetech.NovizAI;

using Microsoft.Purchases.RoleCenters;

pageextension 73725079 "NVZ Noviz AI Purchasing Agent" extends "Purchasing Agent Role Center"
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
