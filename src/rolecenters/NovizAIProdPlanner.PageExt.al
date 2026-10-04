namespace Zeetech.NovizAI;

using Microsoft.Manufacturing.RoleCenters;

pageextension 50108 "Noviz AI Prod Planner" extends "Production Planner Role Center"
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
