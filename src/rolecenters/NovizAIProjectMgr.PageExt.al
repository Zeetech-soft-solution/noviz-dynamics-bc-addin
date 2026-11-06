namespace Zeetech.NovizAI;

using Microsoft.Projects.RoleCenters;

pageextension 73725084 "NVZ Noviz AI Project Mgr" extends "Job Project Manager RC"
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
