namespace Zeetech.NovizAI;

using Microsoft.Projects.RoleCenters;

pageextension 50109 "Noviz AI Project Mgr" extends "Job Project Manager RC"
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
