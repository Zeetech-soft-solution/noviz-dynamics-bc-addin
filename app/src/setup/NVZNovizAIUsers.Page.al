namespace Zeetech.NovizAI;

/// <summary>The Noviz AI Users rows on Noviz AI Setup.</summary>
page 73725079 "NVZ Noviz AI Users"
{
    Caption = 'Noviz AI Users';
    PageType = ListPart;
    SourceTable = "NVZ Noviz AI User";
    ApplicationArea = All;
    DelayedInsert = true;

    layout
    {
        area(Content)
        {
            repeater(Users)
            {
                field("User Name"; Rec."User Name")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies a Business Central user who may use Noviz AI. What they can see or change still follows their own permission sets.';
                }
                field("Noviz AI User ID"; Rec."Noviz AI User ID")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the email Noviz AI knows this user by: their authentication email, else their contact email, else their user name.';
                }
            }
        }
    }
}
