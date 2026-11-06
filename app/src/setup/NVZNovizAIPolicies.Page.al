namespace Zeetech.NovizAI;

/// <summary>The Company Policy rows on Noviz AI Setup.</summary>
page 73725077 "NVZ Noviz AI Policies"
{
    Caption = 'Company Policy';
    PageType = ListPart;
    SourceTable = "NVZ Noviz AI Module Policy";
    ApplicationArea = All;

    layout
    {
        area(Content)
        {
            repeater(Policies)
            {
                field(Module; Rec.Module)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the area the policy applies to. Common applies to every question.';
                }
                field("Strict Policy"; Rec."Strict Policy")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies rules Noviz AI must keep. It refuses a request that breaks one.';
                }
                field("Warning Policy"; Rec."Warning Policy")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies rules Noviz AI points out. It goes ahead and flags the request.';
                }
            }
        }
    }
}
