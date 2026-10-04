namespace Zeetech.NovizAI;

using Microsoft.CRM.RoleCenters;

pageextension 50103 "Noviz AI Sales Rel Mgr" extends "Sales & Relationship Mgr. RC"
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
