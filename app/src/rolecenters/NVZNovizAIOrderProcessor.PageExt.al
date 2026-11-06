namespace Zeetech.NovizAI;

using Microsoft.Sales.RoleCenters;

pageextension 73725076 "NVZ Noviz AI Order Processor" extends "Order Processor Role Center"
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
