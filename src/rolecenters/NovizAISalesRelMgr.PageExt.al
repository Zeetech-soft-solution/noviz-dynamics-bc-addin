namespace Zeetech.NovizAI;

using Microsoft.CRM.RoleCenters;

pageextension 73725078 "NVZ Noviz AI Sales Rel Mgr" extends "Sales & Relationship Mgr. RC"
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
