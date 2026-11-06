namespace Zeetech.NovizAI;

using Microsoft.Manufacturing.RoleCenters;

pageextension 73725083 "NVZ Noviz AI Prod Planner" extends "Production Planner Role Center"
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
