namespace Zeetech.NovizAI;

using Microsoft.Sales.RoleCenters;

pageextension 50101 "Noviz AI Order Processor" extends "Order Processor Role Center"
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
